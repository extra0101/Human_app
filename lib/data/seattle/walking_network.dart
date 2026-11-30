import 'dart:collection';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../../domain/trip.dart';

class SeattleWalkingRoute {
  const SeattleWalkingRoute(this.path, this.meters);

  final List<GeoPoint> path;
  final double meters;
}

typedef _Waypoints = (Uint32List, Uint32List);
typedef _Snap = ({int node, double meters});

class SeattleWalkingNetwork {
  SeattleWalkingNetwork._(this._coordinates, this._forward)
    : _distance = Float64List(_coordinates.length ~/ 2),
      _previous = Int32List(_coordinates.length ~/ 2),
      _visited = Uint32List(_coordinates.length ~/ 2) {
    var start = 0;
    var cell = _cell(_coordinates[0], _coordinates[1]);
    for (var node = 1; node < _nodeCount; node++) {
      final next = _cell(_coordinates[node * 2], _coordinates[node * 2 + 1]);
      if (next == cell) continue;
      _nearby[cell] = (start, node);
      start = node;
      cell = next;
    }
    _nearby[cell] = (start, _nodeCount);
  }

  factory SeattleWalkingNetwork.fromGzipBytes(Uint8List compressed) {
    final bytes = const GZipDecoder().decodeBytes(compressed, verify: true);
    final data = ByteData.sublistView(bytes);
    const header = 12;
    if (bytes.length < header || data.getUint32(0) != 0x4f535731) {
      throw const FormatException('Seattle street network header is invalid.');
    }
    final nodes = data.getUint32(4, Endian.little);
    final edges = data.getUint32(8, Endian.little);
    if (nodes == 0 || bytes.length != header + (3 * nodes + 1 + edges) * 4) {
      throw const FormatException('Seattle street network size is invalid.');
    }
    var offset = data.offsetInBytes + header;
    final network = data.buffer;
    final coordinates = Int32List.view(network, offset, nodes * 2);
    offset += nodes * 8;
    final starts = Uint32List.view(network, offset, nodes + 1);
    offset += (nodes + 1) * 4;
    final neighbors = Uint32List.view(network, offset, edges);
    if (starts.last != edges) {
      throw const FormatException('Seattle street network index is invalid.');
    }
    return SeattleWalkingNetwork._(coordinates, (starts, neighbors));
  }

  static const assetPath = 'assets/service/seattle_walk.bin.gz';
  static const _scale = 1000000;
  static const _latitude = 47400000;
  static const _longitude = -122460000;
  static const _cellSize = 3000;
  static const _snapRadius = 130.0;
  static const _snapTolerance = 45.0;

  final Int32List _coordinates;
  final _Waypoints _forward;
  _Waypoints? _backward;
  final Map<(int, int), (int, int)> _nearby = {};
  final Map<(int, int), List<_Snap>> _snaps = {};
  final Float64List _distance;
  final Int32List _previous;
  final Uint32List _visited;
  int _generation = 0;

  int get _nodeCount => _coordinates.length ~/ 2;

  SeattleWalkingRoute? route(
    GeoPoint from,
    GeoPoint to, {
    double maxMeters = 12000,
  }) => routesFrom(from, [to], maxMeters: maxMeters).single;

  /// Searches once for every target in input order. With [reverse], the
  /// search follows incoming edges and returns each path from its target
  /// to [from], in the actual direction of walking.
  List<SeattleWalkingRoute?> routesFrom(
    GeoPoint from,
    Iterable<GeoPoint> destinations, {
    required double maxMeters,
    bool reverse = false,
  }) {
    final targets = destinations.toList(growable: false);
    final results = List<SeattleWalkingRoute?>.filled(targets.length, null);
    if (targets.isEmpty || maxMeters < 0 || !maxMeters.isFinite) return results;
    final source = _key(from);
    final targetNodes = <int, List<(int, double)>>{};
    for (final (index, target) in targets.indexed) {
      final point = _key(target);
      if (source == point) {
        results[index] = SeattleWalkingRoute([from], 0);
      } else if (_meters(source, point) <= maxMeters) {
        for (final snap in _snap(point)) {
          (targetNodes[snap.node] ??= []).add((index, snap.meters));
        }
      }
    }
    if (targetNodes.isEmpty) return results;
    final initial = _snap(source);
    if (initial.isEmpty) return results;
    final goal = targets.length == 1 ? _key(targets.single) : null;
    final (starts, neighbors) = reverse
        ? (_backward ??= _reverseEdges())
        : _forward;
    final maxTargetMeters = Float64List(targets.length)
      ..fillRange(0, targets.length, maxMeters);
    final targetEnd = Int32List(targets.length)
      ..fillRange(0, targets.length, -1);
    final queue = SplayTreeSet<(double, int, double)>((a, b) {
      final order = a.$1.compareTo(b.$1);
      return order == 0 ? a.$2.compareTo(b.$2) : order;
    });
    final generation = ++_generation;
    void insert(int node, double traveled, int previous) {
      if (_visited[node] == generation && _distance[node] <= traveled) {
        return;
      }
      final priority =
          traveled + (goal == null ? 0 : _meters(_point(node), goal));
      final limit = goal == null ? maxMeters : maxTargetMeters.single;
      if (priority > limit) return;
      _visited[node] = generation;
      _distance[node] = traveled;
      _previous[node] = previous;
      queue.add((priority, node, traveled));
    }

    for (final snap in initial) {
      insert(snap.node, snap.meters, -1);
    }
    while (queue.isNotEmpty) {
      final item = queue.first;
      queue.remove(item);
      final (priority, node, traveled) = item;
      if (goal != null && priority > maxTargetMeters.single) break;
      if (traveled != _distance[node]) continue;
      if (targetNodes[node] case final matches?) {
        for (final (target, snapMeters) in matches) {
          final distance = traveled + snapMeters;
          if (distance <= maxTargetMeters[target]) {
            maxTargetMeters[target] = distance;
            targetEnd[target] = node;
          }
        }
      }
      final point = _point(node);
      for (var i = starts[node]; i < starts[node + 1]; i++) {
        final next = neighbors[i];
        insert(next, traveled + _meters(point, _point(next)), node);
      }
    }
    for (final (target, end) in targetEnd.indexed) {
      if (end < 0) continue;
      final path = <GeoPoint>[];
      for (var node = end; node != -1; node = _previous[node]) {
        final (latitude, longitude) = _point(node);
        path.add(GeoPoint(latitude / _scale, longitude / _scale));
      }
      results[target] = SeattleWalkingRoute(
        reverse ? path : path.reversed.toList(growable: false),
        maxTargetMeters[target],
      );
    }
    return results;
  }

  _Waypoints _reverseEdges() {
    final (starts, neighbors) = _forward;
    final reversedStarts = Uint32List(starts.length);
    final reversedNeighbors = Uint32List(neighbors.length);
    for (final node in neighbors) {
      reversedStarts[node + 1]++;
    }
    for (var node = 1; node < starts.length; node++) {
      reversedStarts[node] += reversedStarts[node - 1];
    }
    final writing = Uint32List.fromList(reversedStarts);
    for (var node = 0; node < _nodeCount; node++) {
      for (var index = starts[node]; index < starts[node + 1]; index++) {
        reversedNeighbors[writing[neighbors[index]]++] = node;
      }
    }
    return (reversedStarts, reversedNeighbors);
  }

  List<_Snap> _snap((int, int) point) {
    if (_snaps[point] case final cached?) return cached;
    final (y, x) = _cell(point.$1, point.$2);
    final options = <_Snap>[];
    for (var row = y - 1; row <= y + 1; row++) {
      for (var column = x - 1; column <= x + 1; column++) {
        if (_nearby[(row, column)] case (final start, final end)) {
          for (var node = start; node < end; node++) {
            final meters = _meters(point, _point(node));
            if (meters <= _snapRadius) {
              options.add((node: node, meters: meters));
            }
          }
        }
      }
    }
    options.sort((a, b) => a.meters.compareTo(b.meters));
    final closest = options.isEmpty
        ? const <_Snap>[]
        : options
              .takeWhile(
                (option) =>
                    option.meters <= options.first.meters + _snapTolerance,
              )
              .take(12)
              .toList(growable: false);
    if (_snaps.length >= 8192) _snaps.remove(_snaps.keys.first);
    return _snaps[point] = closest;
  }

  (int, int) _point(int node) =>
      (_coordinates[node * 2], _coordinates[node * 2 + 1]);

  static (int, int) _cell(int latitude, int longitude) => (
    ((latitude - _latitude) / _cellSize).floor(),
    ((longitude - _longitude) / _cellSize).floor(),
  );

  static (int, int) _key(GeoPoint point) =>
      ((point.latitude * _scale).round(), (point.longitude * _scale).round());

  static double _meters((int, int) from, (int, int) to) {
    final north = (from.$1 - to.$1) * .111132;
    final east = (from.$2 - to.$2) * .075085;
    return math.sqrt(north * north + east * east);
  }
}
