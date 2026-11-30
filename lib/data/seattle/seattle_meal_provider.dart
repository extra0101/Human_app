import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';

import '../../domain/trip.dart';
import 'address_search.dart';
import 'dish_photos.dart';
import 'planning_worker.dart'
    if (dart.library.io) 'planning_worker_native.dart';
import 'scheduled_network.dart';
import 'walking_network.dart';

const metroNotice =
    'Transit scheduling, geographic, and real-time data provided by permission of King County';
const osmNotice = '© OpenStreetMap contributors';

DateTime inSeattleTime(DateTime value) =>
    SeattleScheduledNetwork.pacificTime(value);

DateTime seattleWallTime(int year, int month, int day, int hour, int minute) =>
    SeattleScheduledNetwork.pacificDateTime(year, month, day, hour, minute);

class SeattlePlanningException implements Exception {
  const SeattlePlanningException(this.message);
  final String message;
  @override
  String toString() => message;
}

class SeattleMealProvider implements RouteProvider {
  SeattleMealProvider._();
  static final shared = SeattleMealProvider._();
  Future<PlanningRunner>? _worker;
  Future<void>? _routingReady;

  Uint8List _assetBytes(ByteData asset) =>
      asset.buffer.asUint8List(asset.offsetInBytes, asset.lengthInBytes);

  Future<PlanningRunner> _startWorker() async {
    final (stops, restaurants, addresses) = await (
      rootBundle.load(SeattleStopIndex.assetPath),
      rootBundle.load('assets/service/seattle_places.json.gz'),
      rootBundle.load(SeattleAddressSearch.assetPath),
    ).wait;
    return startPlanningWorker((
      _assetBytes(stops),
      _assetBytes(restaurants),
      _assetBytes(addresses),
    ), _initializePlanner);
  }

  Future<PlanningRunner> _runner() async {
    final startup = _worker ??= _startWorker();
    try {
      return await startup;
    } catch (_) {
      if (identical(_worker, startup)) _worker = null;
      throw const SeattlePlanningException(
        'Seattle trip data could not be opened.',
      );
    }
  }

  Future<T> _send<T>(Object command) async {
    final run = await _runner();
    try {
      return await run(command) as T;
    } on TimeoutException {
      throw const SeattlePlanningException(
        'Trip planning timed out. Try again.',
      );
    }
  }

  Future<List<SeattleLocation>> locationSuggestions(String query) =>
      _send(query);

  Future<void> _loadRoutingNetwork() async {
    final (run, schedule, walking) = await (
      _runner(),
      rootBundle.load(SeattleScheduledNetwork.assetPath),
      rootBundle.load(SeattleWalkingNetwork.assetPath),
    ).wait;
    await run(_RoutingAssets(_assetBytes(schedule), _assetBytes(walking)));
  }

  Future<void> _ensureRoutingNetwork() async {
    final loading = _routingReady ??= _loadRoutingNetwork();
    try {
      await loading;
    } catch (_) {
      if (identical(loading, _routingReady)) _routingReady = null;
      throw const SeattlePlanningException(
        'The Seattle routing data could not be loaded. Try again or open the trip in Google Maps.',
      );
    }
  }

  @override
  Future<TripPlan?> normal(TripRequest request) async {
    await _ensureRoutingNetwork();
    return _send(request);
  }

  @override
  Future<List<TripPlan>> search(TripRequest request, MealFilters filters) =>
      replan(request, filters);

  Future<List<TripPlan>> replan(
    TripRequest request,
    MealFilters filters, {
    Iterable<String> excludedPlanIds = const [],
  }) async {
    await _ensureRoutingNetwork();
    return _send((request, filters, excludedPlanIds.toSet()));
  }
}

class _RoutingAssets {
  const _RoutingAssets(this.schedule, this.walking);
  final Uint8List schedule;
  final Uint8List walking;
}

Future<PlanningCommand> _initializePlanner(PlanningAssets assets) async {
  try {
    final (stopData, restaurantData, addressData) = assets;
    if (kIsWeb) await Future<void>.delayed(Duration.zero);
    final stopIndex = SeattleStopIndex.fromGzipBytes(stopData);
    final venues =
        (decodeSeattleAsset(restaurantData)['places'] as List<dynamic>)
            .cast<List<dynamic>>()
            .map(_Venue.fromJson)
            .toList(growable: false);
    if (kIsWeb) await Future<void>.delayed(Duration.zero);
    final locations = SeattleAddressSearch.fromJson(
      decodeSeattleAsset(addressData),
      stopIndex: stopIndex,
      places: venues.map(
        (venue) => SeattleLocation(
          id: 'venue:${venue.id}',
          name: venue.name,
          location: venue.location,
          isAddress: false,
          secondaryText: venue.address,
        ),
      ),
    );
    late _SeattlePlanner planner;
    return (command) {
      try {
        if (command is _RoutingAssets) {
          final network = SeattleScheduledNetwork.fromGzipBytes(
            command.schedule,
          );
          network.setWalkingNetwork(
            SeattleWalkingNetwork.fromGzipBytes(command.walking),
          );
          planner = _SeattlePlanner(network, locations, venues);
          return true;
        }
        return switch (command) {
          String query => locations.search(query),
          TripRequest request => planner.normal(request),
          (TripRequest request, MealFilters filters, Set<String> excluded) =>
            planner.meals(request, filters, excluded),
          _ => throw ArgumentError('Unsupported planning request'),
        };
      } on SeattlePlanningException {
        rethrow;
      } catch (_) {
        throw const SeattlePlanningException(
          'Seattle transit data could not be read.',
        );
      }
    };
  } catch (_) {
    throw const SeattlePlanningException(
      'Seattle trip data could not be opened.',
    );
  }
}

class _Venue {
  const _Venue({
    required this.id,
    required this.name,
    required this.location,
    required this.amenity,
    required this.cuisine,
    required this.vegetarian,
    required this.site,
    required this.address,
    required this.vegan,
  });

  factory _Venue.fromJson(List<dynamic> row) => _Venue(
    id: row[0] as String,
    name: row[1] as String,
    location: GeoPoint((row[2] as num).toDouble(), (row[3] as num).toDouble()),
    amenity: row[4] as String? ?? 'restaurant',
    cuisine: row[5] as String?,
    vegetarian: row[6] as String?,
    site: row[7] as String?,
    address: row[8] as String?,
    vegan: row[9] as String?,
  );

  final String id;
  final String name;
  final GeoPoint location;
  final String amenity;
  final String? cuisine;
  final String? vegetarian;
  final String? site;
  final String? address;
  final String? vegan;

  bool get markedVegan =>
      vegan != 'no' &&
      (const ['yes', 'only'].contains(vegan) ||
          (cuisine ?? '').split(';').contains('vegan'));

  bool get markedVegetarian =>
      const ['yes', 'only'].contains(vegetarian) ||
      const ['yes', 'only'].contains(vegan) ||
      (cuisine ?? '')
          .split(';')
          .any((tag) => tag == 'vegetarian' || tag == 'vegan');

  Restaurant get restaurant {
    final photo = seattleDishPhoto(id, cuisine, amenity: amenity);
    return Restaurant(
      name: name,
      dish: markedVegan
          ? 'Vegan options listed'
          : markedVegetarian
          ? 'Vegetarian options listed'
          : 'Check the menu',
      description: [
        ?address,
        'Check today’s hours with the restaurant.',
      ].join(' · '),
      price: null,
      rating: null,
      evidence: markedVegan
          ? 'OpenStreetMap lists vegan options. Confirm the dish and its preparation with the restaurant.'
          : markedVegetarian
          ? 'OpenStreetMap lists vegetarian or vegan options. Confirm the dish, meal price and opening hours.'
          : 'Confirm dietary options, meal price, ratings and opening hours before choosing this stop.',
      address: address,
      menuUrl: site,
      location: location,
      photoAsset: photo.asset,
      photoExample: photo.example,
      photoCategoryDefault: photo.categoryDefault,
      photoCredit: photo.credit,
      photoCreditUrl: photo.source,
    );
  }
}

class _SeattlePlanner {
  const _SeattlePlanner(this.network, this.locations, this.venues);

  final SeattleScheduledNetwork network;
  final SeattleAddressSearch locations;
  final List<_Venue> venues;

  (SeattleLocation, SeattleLocation) _endpoints(TripRequest request) {
    if (!network.covers(request.departure)) {
      throw const SeattlePlanningException(
        'There is no bundled service timetable for that date. Choose another date or check Google Maps.',
      );
    }
    SeattleLocation resolve(String name, String? id, GeoPoint? point) {
      if (id != null && point != null) {
        return SeattleLocation(
          id: id,
          name: name,
          location: point,
          isAddress: true,
        );
      }
      final stop = id == null ? null : network.findStopById(id);
      if (stop != null) {
        return SeattleLocation(
          id: stop.id,
          name: stop.name,
          location: stop.location,
          isAddress: false,
        );
      }
      final matches = locations.search(name, limit: 2);
      if (matches.length == 1) return matches.single;
      throw const SeattlePlanningException(
        'Choose a matching Seattle-area address or place.',
      );
    }

    return (
      resolve(request.origin, request.originId, request.originPoint),
      resolve(
        request.destination,
        request.destinationId,
        request.destinationPoint,
      ),
    );
  }

  TripPlan? normal(TripRequest request) {
    final (origin, destination) = _endpoints(request);
    final journey = network.route(
      origin.location,
      destination.location,
      departure: request.departure,
      deadline: request.deadline,
      maxWalk: 45,
    );
    if (journey == null) return null;
    return _plan(request, origin, destination, journey.legs, journey.arrival);
  }

  List<TripPlan> meals(
    TripRequest request,
    MealFilters filters,
    Set<String> excluded,
  ) {
    final (origin, destination) = _endpoints(request);
    final direct = network.route(
      origin.location,
      destination.location,
      departure: request.departure,
      deadline: request.deadline,
      maxWalk: 45,
    );
    if (direct == null) return [];

    final corridor = [
      origin.location,
      for (final leg in direct.legs) ...leg.path,
      destination.location,
    ];
    final offers =
        [
          for (final venue in venues)
            if (!excluded.contains(venue.id) &&
                (switch (filters.diet) {
                  'Vegan' => venue.markedVegan,
                  'Vegetarian' => venue.vegetarian != 'no',
                  _ => true,
                }))
              (venue: venue, km: _corridorDistance(venue.location, corridor)),
        ].where((candidate) => candidate.km < .9).toList()..sort((a, b) {
          final aScore =
              a.km +
              (filters.diet == 'Vegetarian' && !a.venue.markedVegetarian
                  ? .35
                  : 0);
          final bScore =
              b.km +
              (filters.diet == 'Vegetarian' && !b.venue.markedVegetarian
                  ? .35
                  : 0);
          return aScore.compareTo(bScore);
        });

    final plans = <TripPlan>[];
    final mealDuration = Duration(minutes: filters.mealMinutes);
    final beforeMealDeadline = request.deadline.subtract(mealDuration);
    for (final offer in offers.take(14)) {
      final venue = offer.venue;
      final before = network.route(
        origin.location,
        venue.location,
        departure: request.departure,
        deadline: beforeMealDeadline,
        maxWalk: filters.maxWalk,
      );
      if (before == null) continue;
      final used = _walkMinutes(before.legs);
      final after = network.route(
        venue.location,
        destination.location,
        departure: before.arrival.add(mealDuration),
        deadline: request.deadline,
        maxWalk: filters.maxWalk - used,
      );
      if (after == null || used + _walkMinutes(after.legs) > filters.maxWalk) {
        continue;
      }
      final added = math.max(
        0,
        after.arrival.difference(direct.arrival).inMinutes -
            filters.mealMinutes,
      );
      if (added > filters.maxAdded) continue;
      plans.add(
        _plan(
          request,
          origin,
          destination,
          [...before.legs, ...after.legs],
          after.arrival,
          venue: venue,
          beforeMealLegs: before.legs.length,
          mealArrival: before.arrival,
          mealMinutes: filters.mealMinutes,
          added: added,
        ),
      );
      if (plans.length >= 6) break;
    }
    return plans..sort((a, b) => a.addedMinutes.compareTo(b.addedMinutes));
  }

  TripPlan _plan(
    TripRequest request,
    SeattleLocation origin,
    SeattleLocation destination,
    List<TripLeg> legs,
    DateTime arrival, {
    _Venue? venue,
    int mealMinutes = 0,
    int? beforeMealLegs,
    DateTime? mealArrival,
    int added = 0,
  }) => TripPlan(
    id: venue?.id ?? 'normal',
    restaurant: venue?.restaurant,
    legs: legs,
    arrival: inSeattleTime(arrival),
    addedMinutes: added,
    deadline: inSeattleTime(request.deadline),
    origin: origin.name,
    destination: destination.name,
    originPoint: origin.location,
    destinationPoint: destination.location,
    isScheduled: true,
    mealMinutes: mealMinutes,
    mealStopAfterLeg: beforeMealLegs,
    mealArrival: mealArrival == null ? null : inSeattleTime(mealArrival),
    note:
        'Scheduled transit · Walking times follow mapped paths at an estimated pace.',
  );

  static int _walkMinutes(List<TripLeg> legs) => legs
      .where((leg) => leg.kind == LegKind.walk)
      .fold(0, (sum, leg) => sum + leg.minutes);

  static double _corridorDistance(GeoPoint point, List<GeoPoint> corridor) {
    final longitudeScale = math.cos(point.latitude * math.pi / 180) * 111.1;
    (double, double) relative(GeoPoint p) => (
      (p.longitude - point.longitude) * longitudeScale,
      (p.latitude - point.latitude) * 111.1,
    );
    var best = double.infinity;
    var previous = relative(corridor.first);
    for (final location in corridor.skip(1)) {
      final current = relative(location);
      final dx = current.$1 - previous.$1;
      final dy = current.$2 - previous.$2;
      final length = dx * dx + dy * dy;
      final progress = length == 0
          ? 0.0
          : (-(previous.$1 * dx + previous.$2 * dy) / length).clamp(0.0, 1.0);
      final x = previous.$1 + dx * progress;
      final y = previous.$2 + dy * progress;
      best = math.min(best, x * x + y * y);
      previous = current;
    }
    return math.sqrt(best);
  }
}
