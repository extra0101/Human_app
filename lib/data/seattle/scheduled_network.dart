import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data' show Int32List;

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/services.dart';
import 'package:timezone/data/latest_10y.dart' as timezone_data;
import 'package:timezone/timezone.dart' as timezone;

import '../../domain/trip.dart';
import 'walking_network.dart';

class SeattleStop {
  const SeattleStop({
    required this.id,
    required this.name,
    required this.location,
    this.fareZone,
  });

  factory SeattleStop.fromRow(List<dynamic> row) => SeattleStop(
    id: row[0] as String,
    name: row[1] as String,
    location: GeoPoint((row[2] as num).toDouble(), (row[3] as num).toDouble()),
    fareZone: row.length > 4 ? row[4] as String? : null,
  );

  final String id;
  final String name;
  final GeoPoint location;
  final String? fareZone;
}

class SeattleStopIndex {
  SeattleStopIndex(this._stops)
    : _searchNames = _stops.map((stop) => _normalize(stop.name)).toList();

  factory SeattleStopIndex.fromGzipBytes(List<int> bytes) => SeattleStopIndex([
    for (final row in (decodeSeattleAsset(bytes)['stops'] as List).cast<List>())
      SeattleStop.fromRow(row),
  ]);

  static const assetPath = 'assets/service/seattle_stops.json.gz';

  final List<SeattleStop> _stops;
  final List<String> _searchNames;

  List<SeattleStop> findStops(String query, {int limit = 10}) {
    final needle = _normalize(query);
    if (needle.isEmpty || limit <= 0) return const [];
    final words = needle.split(' ');
    final ranked = <(int, int)>[];
    for (final (index, name) in _searchNames.indexed) {
      final score = name == needle
          ? 0
          : name.startsWith(needle)
          ? 1
          : name.contains(needle)
          ? 2
          : words.every(name.contains)
          ? 3
          : -1;
      if (score >= 0) ranked.add((index, score));
    }
    ranked.sort((a, b) {
      final rank = a.$2.compareTo(b.$2);
      if (rank != 0) return rank;
      final nameSize = _searchNames[a.$1].length.compareTo(
        _searchNames[b.$1].length,
      );
      return nameSize != 0 ? nameSize : a.$1.compareTo(b.$1);
    });
    final result = <SeattleStop>[];
    for (final (index, _) in ranked) {
      final stop = _stops[index];
      if (result.any(
        (item) =>
            item.name == stop.name &&
            SeattleScheduledNetwork.distanceMetres(
                  item.location,
                  stop.location,
                ) <
                250,
      )) {
        continue;
      }
      result.add(stop);
      if (result.length == limit) break;
    }
    return result;
  }

  static String _normalize(String value) => value
      .toLowerCase()
      .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')
      .replaceAll(RegExp(r'\bsea tac\b'), 'seatac')
      .replaceAll(RegExp(r'\buniv\b'), 'university')
      .replaceAll(RegExp(r'\bint l\b'), 'international')
      .replaceAll(RegExp(r'\bstation\b'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

class ScheduledJourney {
  const ScheduledJourney({required this.legs, required this.arrival});

  final List<TripLeg> legs;
  final DateTime arrival;

  int get walkMinutes => legs.fold(
    0,
    (total, leg) => total + (leg.kind == LegKind.walk ? leg.minutes : 0),
  );

  Iterable<GeoPoint> get path => legs.expand((leg) => leg.path);
}

/// Searches timestamped service with a bound on total estimated walking.
///
/// Transit times are taken from GTFS stop calls. With a pedestrian network,
/// walking time uses mapped distance at a 4 km/h pace.
/// The search includes walk transfers up to 400 metres and two minutes of
/// boarding time after an earlier transit leg.
class SeattleScheduledNetwork {
  SeattleScheduledNetwork._({
    required this.stops,
    required this.generatedAt,
    required this.firstServiceDate,
    required this.lastServiceDate,
    required List<_Pattern> patterns,
    required List<Set<int>> services,
    required int maxStopTime,
  }) : _services = services,
       _maxStopTime = maxStopTime,
       _callsByStop = List.generate(stops.length, (_) => []),
       _byStopId = {for (final stop in stops) stop.id: stop} {
    for (final pattern in patterns) {
      for (var position = 0; position < pattern.stops.length - 1; position++) {
        if (pattern.flags[position] & _noPickup == 0) {
          _callsByStop[pattern.stops[position]].add((pattern, position));
        }
      }
    }
    for (final (index, stop) in stops.indexed) {
      (_stopGrid[_gridCell(stop.location)] ??= []).add(index);
    }
  }

  static const assetPath = 'assets/service/seattle.json.gz';
  static const _noPickup = 1;
  static const _noDropOff = 2;
  static const _secondsPerDay = 86400;
  static const _walkMetresPerMinute = 4000 / 60;
  static const _walkAllowance = 1.25;
  static const _transferMetres = 400.0;
  static const _minimumTransferSeconds = 120;
  static const _gridSize = .008;

  static timezone.Location? _seattle;
  static timezone.Location get _zone {
    if (_seattle case final result?) return result;
    timezone_data.initializeTimeZones();
    return _seattle = timezone.getLocation('America/Los_Angeles');
  }

  static timezone.TZDateTime pacificTime(DateTime value) =>
      timezone.TZDateTime.from(value, _zone);

  static DateTime pacificDateTime(
    int year,
    int month,
    int day, [
    int hour = 0,
    int minute = 0,
  ]) => timezone.TZDateTime(_zone, year, month, day, hour, minute);

  final List<SeattleStop> stops;
  final DateTime? generatedAt;
  final DateTime? firstServiceDate;
  final DateTime? lastServiceDate;

  final int _maxStopTime;
  final List<Set<int>> _services;
  final List<List<(_Pattern, int)>> _callsByStop;
  late final stopIndex = SeattleStopIndex(stops);
  final Map<String, SeattleStop> _byStopId;
  final _stopGrid = <(int, int), List<int>>{};
  final _transferCache = <int, Map<int, _WalkConnection>>{};
  final _accessCache =
      <(double, double, double, bool), Map<int, _WalkConnection>>{};
  SeattleWalkingNetwork? _walkingNetwork;

  void setWalkingNetwork(SeattleWalkingNetwork network) {
    _walkingNetwork = network;
    _transferCache.clear();
    _accessCache.clear();
  }

  static Future<SeattleScheduledNetwork> load({AssetBundle? bundle}) async {
    final data = await (bundle ?? rootBundle).load(assetPath);
    return compute(
      fromGzipBytes,
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
  }

  static SeattleScheduledNetwork fromGzipBytes(List<int> bytes) =>
      SeattleScheduledNetwork.fromJson(decodeSeattleAsset(bytes));

  factory SeattleScheduledNetwork.fromJson(Map<String, dynamic> json) {
    final network = (json['network'] as Map<String, dynamic>?) ?? json;
    final zone = network['timezone'];
    if (zone != null && zone != 'America/Los_Angeles') {
      throw FormatException('Unexpected transit schedule timezone: $zone');
    }
    final stops = [
      for (final row in (network['stops'] as List).cast<List>())
        SeattleStop.fromRow(row),
    ];
    final services = [
      for (final service in (network['services'] as List).cast<List>())
        service.cast<int>().toSet(),
    ];
    final modes = [
      for (final row in (network['routes'] as List).cast<List>())
        _Service(
          name: row[0] as String,
          type: row[1] as int,
          agency: row[2] as String?,
          agencyUrl: row.length > 3 ? row[3] as String? : null,
          fares: [
            if (row.length > 4)
              for (final rule in (row[4] as List).cast<List>())
                _FareRule(
                  rule[0] as String?,
                  rule[1] as String?,
                  rule[2] as int,
                ),
          ],
        ),
    ];
    final shapes = [
      for (final row in (network['shapes'] as List? ?? []).cast<List>())
        Int32List.fromList(row.cast<int>()),
    ];
    final geometry = [
      for (final row
          in (network['shapeAlignments'] as List? ?? []).cast<List>())
        _TripGeometry(shapes[row[0] as int], (row[1] as List).cast<num?>()),
    ];
    final groups = <String, _Pattern>{};
    var maxStopTime = 0;
    for (final row in (network['trips'] as List).cast<List>()) {
      final routeIndex = row[0] as int;
      final service = row[1] as int;
      final calls = (row[2] as List).cast<List>();
      if (calls.length < 2 || services[service].isEmpty) continue;
      final key = StringBuffer('$routeIndex:');
      final positions = Int32List(calls.length);
      final flags = Uint8List(calls.length);
      final arrivals = Int32List(calls.length);
      final departures = Int32List(calls.length);
      for (final (index, call) in calls.indexed) {
        positions[index] = call[0] as int;
        arrivals[index] = call[1] as int;
        departures[index] = call[2] as int;
        flags[index] = call.length > 3 ? call[3] as int : 0;
        key.write('${positions[index]}/${flags[index]},');
        maxStopTime = math.max(maxStopTime, departures[index]);
      }
      final pattern = groups.putIfAbsent(
        key.toString(),
        () => _Pattern(modes[routeIndex], positions, flags),
      );
      final alignment = row.length > 3 ? row[3] as int? : null;
      pattern.trips.add(
        _Trip(
          service,
          arrivals,
          departures,
          geometry: alignment == null ? null : geometry[alignment],
          baseFare: row.length > 4 ? row[4] as int? : null,
        ),
      );
    }
    final allDays = services.expand((service) => service).toSet().toList()
      ..sort();
    final first = network['serviceStart'] as int? ?? allDays.firstOrNull;
    final last = network['serviceEnd'] as int? ?? allDays.lastOrNull;
    final generated = network['generatedAt'];
    return SeattleScheduledNetwork._(
      stops: List.unmodifiable(stops),
      generatedAt: generated is String ? DateTime.tryParse(generated) : null,
      firstServiceDate: first == null ? null : _fromDateKey(first),
      lastServiceDate: last == null ? null : _fromDateKey(last),
      patterns: groups.values.toList(growable: false),
      services: services,
      maxStopTime: maxStopTime,
    );
  }

  bool covers(DateTime value) {
    final first = firstServiceDate;
    final last = lastServiceDate;
    if (first == null || last == null) return false;
    final day = _dateKey(pacificTime(value));
    return day >= _dateKey(first) && day <= _dateKey(last);
  }

  SeattleStop? findStopById(String id) => _byStopId[id];

  List<SeattleStop> findStops(String query, {int limit = 10}) =>
      stopIndex.findStops(query, limit: limit);

  List<SeattleStop> closestStops(
    GeoPoint point, {
    int limit = 10,
    double maxMeters = 1400,
  }) {
    if (limit <= 0) return const [];
    final ranked = _near(point, maxMeters).toList()
      ..sort((a, b) => a.$2.compareTo(b.$2));
    return [for (final (index, _) in ranked.take(limit)) stops[index]];
  }

  /// Finds the earliest feasible arrival within the requested limits.
  ///
  /// At most [maxBoardings] vehicles are used. When arrivals tie, use fewer
  /// boardings, then fewer walking minutes.
  ScheduledJourney? route(
    GeoPoint origin,
    GeoPoint destination, {
    required DateTime departure,
    required DateTime deadline,
    int maxWalk = 25,
    int maxBoardings = 3,
  }) {
    if (maxWalk < 0 || maxBoardings < 0 || deadline.isBefore(departure)) {
      return null;
    }
    final start = (departure.millisecondsSinceEpoch + 999) ~/ 1000;
    final end = deadline.millisecondsSinceEpoch ~/ 1000;
    var best = _directWalk(origin, destination, start, end, maxWalk);
    if (maxBoardings == 0 || _services.isEmpty || start > end) {
      return best?.journey();
    }
    final days = _scheduleDays(departure, deadline);
    if (days.isEmpty) return best?.journey();
    final maxMetres = maxWalk * _walkMetresPerMinute;
    final finalWalk = _access(destination, maxMetres, reverse: true);
    if (finalWalk.isEmpty) return best?.journey();
    var ready = <int, List<_Label>>{};
    for (final MapEntry(key: index, value: access) in _access(
      origin,
      maxMetres,
    ).entries) {
      final minutes = access.minutes;
      final arrival = start + minutes * 60;
      if (minutes > maxWalk || arrival > (best?.time ?? end)) continue;
      ready[index] = [_Label(arrival, minutes, access.step(null, start))];
    }
    final seen = <int, List<_Label>>{
      for (final entry in ready.entries) entry.key: [...entry.value],
    };
    for (
      var boardings = 1;
      boardings <= maxBoardings && ready.isNotEmpty;
      boardings++
    ) {
      final arrivals = _rideRound(ready, seen, days, best?.time ?? end);
      for (final entry in arrivals.entries) {
        final exitWalk = finalWalk[entry.key];
        for (final label in entry.value) {
          if (exitWalk != null && label.walk + exitWalk.minutes <= maxWalk) {
            final extraWalk = exitWalk.minutes;
            final finish = label.time + extraWalk * 60;
            if (finish <= end &&
                (best?.isWorse(finish, boardings, label.walk + extraWalk) ??
                    true)) {
              best = _Best(
                finish,
                boardings,
                label.walk + extraWalk,
                exitWalk.step(label.step, label.time),
              );
            }
          }
          _addLabel(seen, entry.key, label);
        }
      }
      if (boardings < maxBoardings) {
        ready = _readyAfterTransfers(arrivals, maxWalk, best?.time ?? end);
      }
    }
    return best?.journey();
  }

  _Best? _directWalk(
    GeoPoint origin,
    GeoPoint destination,
    int start,
    int end,
    int maxWalk,
  ) {
    final maximum =
        math.min(maxWalk, (end - start) ~/ 60) * _walkMetresPerMinute;
    final walker = _walkingNetwork;
    final _WalkConnection walk;
    if (walker == null) {
      walk = _WalkConnection(
        _estimateWalk(distanceMetres(origin, destination)),
        const [],
      );
    } else {
      if (maximum < 0) return null;
      final connection = walker.route(origin, destination, maxMeters: maximum);
      if (connection == null) return null;
      walk = _WalkConnection.mapped(connection);
    }
    final minutes = walk.minutes;
    final arrival = start + minutes * 60;
    if (minutes > maxWalk || arrival > end) return null;
    return _Best(arrival, 0, minutes, walk.step(null, start));
  }

  Map<int, _WalkConnection> _access(
    GeoPoint point,
    double maxMetres, {
    bool reverse = false,
  }) {
    final key = (point.latitude, point.longitude, maxMetres, reverse);
    if (_accessCache[key] case final cached?) return cached;
    final result = _nearbyWalks(point, maxMetres, reverse: reverse);
    if (_accessCache.length >= 64) _accessCache.remove(_accessCache.keys.first);
    return _accessCache[key] = result;
  }

  Map<int, _WalkConnection> _nearbyWalks(
    GeoPoint point,
    double maxMetres, {
    bool reverse = false,
  }) {
    final nearby = _near(point, maxMetres).toList(growable: false);
    final walker = _walkingNetwork;
    if (walker == null) {
      return {
        for (final (index, distance) in nearby)
          index: _WalkConnection(_estimateWalk(distance), const []),
      };
    }
    final routes = walker.routesFrom(
      point,
      [for (final (index, _) in nearby) stops[index].location],
      maxMeters: maxMetres,
      reverse: reverse,
    );
    return {
      for (final (position, (index, _)) in nearby.indexed)
        if (routes[position] case final route?)
          index: _WalkConnection.mapped(route),
    };
  }

  Map<int, List<_Label>> _rideRound(
    Map<int, List<_Label>> ready,
    Map<int, List<_Label>> seen,
    List<_ScheduleDay> days,
    int cutoff,
  ) {
    final reached = <_Pattern, Map<int, List<_Label>>>{};
    for (final entry in ready.entries) {
      for (final (pattern, position) in _callsByStop[entry.key]) {
        (reached[pattern] ??= {})[position] = entry.value;
      }
    }
    final arrivals = <int, List<_Label>>{};
    for (final entry in reached.entries) {
      final pattern = entry.key;
      final boardings = <(int, int), Map<int, _Label>>{};
      for (final source in entry.value.entries) {
        final position = source.key;
        final order = pattern.departureOrder(position);
        for (final (dayIndex, day) in days.indexed) {
          final latest = cutoff - day.start;
          for (final label in source.value) {
            final earliest = label.time - day.start;
            if (earliest > latest) continue;
            var next = _lowerBound(order, pattern.trips, position, earliest);
            while (next < order.length) {
              final tripIndex = order[next++];
              final trip = pattern.trips[tripIndex];
              if (trip.departures[position] > latest) break;
              if (!_services[trip.service].contains(day.key)) continue;
              final options = boardings[(dayIndex, tripIndex)] ??= {};
              final previous = options[position];
              if (previous == null || label.walk < previous.walk) {
                options[position] = label;
              }
            }
          }
        }
      }
      for (final instance in boardings.entries) {
        final (dayIndex, tripIndex) = instance.key;
        final trip = pattern.trips[tripIndex];
        final day = days[dayIndex];
        var from = -1;
        _Label? onVehicle;
        for (var position = 0; position < pattern.stops.length; position++) {
          final time = day.start + trip.arrivals[position];
          if (time > cutoff) break;
          final stop = pattern.stops[position];
          if (onVehicle != null &&
              pattern.flags[position] & _noDropOff == 0 &&
              !_isDominated(seen[stop], time, onVehicle.walk) &&
              !_isDominated(arrivals[stop], time, onVehicle.walk)) {
            _addLabel(
              arrivals,
              stop,
              _Label(
                time,
                onVehicle.walk,
                _RideStep(
                  onVehicle.step,
                  pattern,
                  trip,
                  stops,
                  from,
                  position,
                  day.start + trip.departures[from],
                  time,
                ),
              ),
            );
          }
          final candidate = instance.value[position];
          if (candidate != null &&
              (onVehicle == null || candidate.walk < onVehicle.walk)) {
            from = position;
            onVehicle = candidate;
          }
        }
      }
    }
    return arrivals;
  }

  Map<int, List<_Label>> _readyAfterTransfers(
    Map<int, List<_Label>> arrivals,
    int maxWalk,
    int cutoff,
  ) {
    final ready = <int, List<_Label>>{};
    for (final entry in arrivals.entries) {
      final from = stops[entry.key].location;
      final transfers = _transferCache.putIfAbsent(
        entry.key,
        () => _nearbyWalks(from, _transferMetres),
      );
      for (final MapEntry(key: index, value: transfer) in transfers.entries) {
        final minutes = transfer.minutes;
        for (final label in entry.value) {
          final walk = label.walk + minutes;
          final time = label.time + minutes * 60 + _minimumTransferSeconds;
          if (walk > maxWalk ||
              time > cutoff ||
              _isDominated(ready[index], time, walk)) {
            continue;
          }
          final step = transfer.step(label.step, label.time);
          _addLabel(ready, index, _Label(time, walk, step));
        }
      }
    }
    return ready;
  }

  List<_ScheduleDay> _scheduleDays(DateTime departure, DateTime deadline) {
    final localStart = pacificTime(departure);
    final localEnd = pacificTime(deadline);
    final first = firstServiceDate;
    final last = lastServiceDate;
    if (first == null || last == null) return const [];
    final firstCivil = DateTime.utc(first.year, first.month, first.day);
    final lastCivil = DateTime.utc(last.year, last.month, last.day);
    final overlap = _maxStopTime ~/ _secondsPerDay;
    var day = DateTime.utc(
      localStart.year,
      localStart.month,
      localStart.day - overlap - 1,
    );
    if (day.isBefore(firstCivil)) day = firstCivil;
    var lastDay = DateTime.utc(localEnd.year, localEnd.month, localEnd.day + 1);
    if (lastDay.isAfter(lastCivil)) lastDay = lastCivil;

    final earliest = departure.millisecondsSinceEpoch ~/ 1000;
    final latest = deadline.millisecondsSinceEpoch ~/ 1000;
    final result = <_ScheduleDay>[];
    for (; !day.isAfter(lastDay); day = day.add(const Duration(days: 1))) {
      final noon = timezone.TZDateTime(_zone, day.year, day.month, day.day, 12);
      // GTFS times are relative to local noon minus twelve elapsed hours.
      final offset = noon.millisecondsSinceEpoch ~/ 1000 - 43200;
      if (offset <= latest && offset + _maxStopTime >= earliest) {
        result.add(_ScheduleDay(_dateKey(day), offset));
      }
    }
    return result;
  }

  Iterable<(int, double)> _near(GeoPoint point, double radius) sync* {
    final latitudeDegrees = radius / 110000;
    final longitudeDegrees = radius / 73000;
    final lower = _gridCell(
      GeoPoint(
        point.latitude - latitudeDegrees,
        point.longitude - longitudeDegrees,
      ),
    );
    final upper = _gridCell(
      GeoPoint(
        point.latitude + latitudeDegrees,
        point.longitude + longitudeDegrees,
      ),
    );
    for (var row = lower.$1; row <= upper.$1; row++) {
      for (var column = lower.$2; column <= upper.$2; column++) {
        for (final index in _stopGrid[(row, column)] ?? const <int>[]) {
          final metres = distanceMetres(point, stops[index].location);
          if (metres <= radius) yield (index, metres);
        }
      }
    }
  }

  static (int, int) _gridCell(GeoPoint point) => (
    (point.latitude / _gridSize).floor(),
    (point.longitude / _gridSize).floor(),
  );

  static double distanceMetres(GeoPoint a, GeoPoint b) {
    final north = (a.latitude - b.latitude) * 111195;
    final cosine = math.cos((a.latitude + b.latitude) * math.pi / 360);
    final east = (a.longitude - b.longitude) * 111195 * cosine;
    return math.sqrt(north * north + east * east);
  }

  static int _estimateWalk(double metres) =>
      (metres * _walkAllowance / _walkMetresPerMinute).ceil();

  static DateTime _fromDateKey(int day) =>
      pacificDateTime(day ~/ 10000, (day ~/ 100) % 100, day % 100);

  static int _dateKey(DateTime day) =>
      day.year * 10000 + day.month * 100 + day.day;
}

Map<String, dynamic> decodeSeattleAsset(List<int> bytes) =>
    jsonDecode(
          utf8.decode(const GZipDecoder().decodeBytes(bytes, verify: true)),
        )
        as Map<String, dynamic>;

class _Service {
  const _Service({
    required this.name,
    required this.type,
    required this.agency,
    required this.agencyUrl,
    required this.fares,
  });

  final String name;
  final int type;
  final String? agency;
  final String? agencyUrl;
  final List<_FareRule> fares;

  bool get isBus => type == 3 || type == 11 || (type >= 700 && type < 800);
  String get label =>
      isBus && !name.toLowerCase().startsWith('bus ') ? 'Bus $name' : name;

  int? baseFare(String? origin, String? destination) {
    var specificity = -1;
    final prices = <int>{};
    for (final rule in fares) {
      if (!rule.applies(origin, destination)) continue;
      if (rule.specificity < specificity) continue;
      if (rule.specificity > specificity) {
        prices.clear();
        specificity = rule.specificity;
      }
      prices.add(rule.cents);
    }
    return prices.length == 1 ? prices.single : null;
  }
}

class _FareRule {
  const _FareRule(this.origin, this.destination, this.cents);

  final String? origin;
  final String? destination;
  final int cents;

  int get specificity =>
      (origin == null ? 0 : 1) + (destination == null ? 0 : 1);

  bool applies(String? from, String? to) =>
      (origin == null || origin == from) &&
      (destination == null || destination == to);
}

String _formatFare(int cents) {
  final dollars = cents ~/ 100;
  final remainder = cents % 100;
  return remainder == 0
      ? '\$$dollars'
      : '\$$dollars.${remainder.toString().padLeft(2, '0')}';
}

class _Trip {
  const _Trip(
    this.service,
    this.arrivals,
    this.departures, {
    this.geometry,
    this.baseFare,
  });

  final int service;
  final Int32List arrivals;
  final Int32List departures;
  final _TripGeometry? geometry;
  final int? baseFare;
}

class _TripGeometry {
  const _TripGeometry(this.points, this.stopPositions);

  static const _coordinateScale = 1000000;
  final Int32List points;
  final List<num?> stopPositions;

  List<GeoPoint> clip(int from, int to) {
    final start = stopPositions[from];
    final end = stopPositions[to];
    if (start == null || end == null || end <= start) return const [];
    return [
      _at(start),
      for (var index = start.floor() + 1; index < end; index++) _at(index),
      _at(end),
    ];
  }

  GeoPoint _at(num position) {
    final index = position.floor() * 2;
    final fraction = position - position.floor();
    if (fraction == 0) {
      return GeoPoint(
        points[index] / _coordinateScale,
        points[index + 1] / _coordinateScale,
      );
    }
    double interpolate(int axis) =>
        (points[index + axis] +
            fraction * (points[index + 2 + axis] - points[index + axis])) /
        _coordinateScale;
    return GeoPoint(interpolate(0), interpolate(1));
  }
}

class _Pattern {
  _Pattern(this.service, this.stops, this.flags);

  final _Service service;
  final Int32List stops;
  final Uint8List flags;
  final trips = <_Trip>[];
  final _orders = <int, Int32List>{};

  Int32List departureOrder(int position) => _orders.putIfAbsent(position, () {
    final order = List<int>.generate(trips.length, (index) => index)
      ..sort(
        (a, b) => trips[a].departures[position].compareTo(
          trips[b].departures[position],
        ),
      );
    return Int32List.fromList(order);
  });
}

int _lowerBound(Int32List order, List<_Trip> trips, int position, int time) {
  var lower = 0;
  var upper = order.length;
  while (lower < upper) {
    final middle = (lower + upper) ~/ 2;
    if (trips[order[middle]].departures[position] < time) {
      lower = middle + 1;
    } else {
      upper = middle;
    }
  }
  return lower;
}

class _ScheduleDay {
  const _ScheduleDay(this.key, this.start);

  final int key;
  final int start;
}

class _Label {
  const _Label(this.time, this.walk, this.step);

  final int time;
  final int walk;
  final _Step? step;
}

bool _isDominated(List<_Label>? labels, int time, int walk) =>
    labels?.any((label) => label.time <= time && label.walk <= walk) ?? false;

void _addLabel(Map<int, List<_Label>> labels, int stop, _Label candidate) {
  final atStop = labels[stop] ??= [];
  if (_isDominated(atStop, candidate.time, candidate.walk)) return;
  atStop.removeWhere(
    (label) => label.time >= candidate.time && label.walk >= candidate.walk,
  );
  atStop.add(candidate);
}

class _Best {
  const _Best(this.time, this.boardings, this.walk, this.step);

  final int time;
  final int boardings;
  final int walk;
  final _Step? step;

  bool isWorse(int otherTime, int otherBoardings, int otherWalk) =>
      otherTime < time ||
      (otherTime == time &&
          (otherBoardings < boardings ||
              (otherBoardings == boardings && otherWalk < walk)));

  ScheduledJourney journey() {
    final reverse = <TripLeg>[];
    for (var current = step; current != null; current = current.previous) {
      reverse.add(current.leg());
    }
    return ScheduledJourney(
      legs: reverse.reversed.toList(growable: false),
      arrival: _dateTime(time),
    );
  }
}

class _WalkConnection {
  const _WalkConnection(this.minutes, this.path);

  factory _WalkConnection.mapped(SeattleWalkingRoute route) => _WalkConnection(
    (route.meters / SeattleScheduledNetwork._walkMetresPerMinute).ceil(),
    route.path,
  );

  final int minutes;
  final List<GeoPoint> path;

  _Step? step(_Step? previous, int time) =>
      minutes == 0 ? previous : _WalkStep(previous, path, time, minutes);
}

DateTime _dateTime(int seconds) =>
    timezone.TZDateTime.fromMillisecondsSinceEpoch(
      SeattleScheduledNetwork._zone,
      seconds * 1000,
    );

sealed class _Step {
  const _Step(this.previous);

  final _Step? previous;
  TripLeg leg();
}

class _WalkStep extends _Step {
  const _WalkStep(super.previous, this.path, this.time, this.minutes);

  final List<GeoPoint> path;
  final int time;
  final int minutes;

  @override
  TripLeg leg() => TripLeg(
    kind: LegKind.walk,
    minutes: minutes,
    departure: _dateTime(time),
    arrival: _dateTime(time + minutes * 60),
    path: path,
  );
}

class _RideStep extends _Step {
  const _RideStep(
    super.previous,
    this.pattern,
    this.trip,
    this.stops,
    this.from,
    this.to,
    this.departure,
    this.arrival,
  );

  final _Pattern pattern;
  final _Trip trip;
  final List<SeattleStop> stops;
  final int from;
  final int to;
  final int departure;
  final int arrival;

  @override
  TripLeg leg() {
    final board = stops[pattern.stops[from]];
    final exit = stops[pattern.stops[to]];
    final service = pattern.service;
    final fare =
        trip.baseFare ?? service.baseFare(board.fareZone, exit.fareZone);
    return TripLeg(
      kind: service.isBus ? LegKind.bus : LegKind.transit,
      minutes: (arrival - departure + 59) ~/ 60,
      departure: _dateTime(departure),
      arrival: _dateTime(arrival),
      service: service.label,
      fare: fare == null ? null : _formatFare(fare),
      boardStop: board.name,
      exitStop: exit.name,
      boardPoint: board.location,
      exitPoint: exit.location,
      path: trip.geometry?.clip(from, to) ?? const [],
      agency: service.agency,
      agencyUrl: service.agencyUrl,
    );
  }
}
