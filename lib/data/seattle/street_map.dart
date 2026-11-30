import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter/services.dart';

import '../../domain/trip.dart';

enum SeattleMapKind { major, local, path, park, water, shoreline }

class SeattleMapStreet {
  SeattleMapStreet._(this.kind, this.name, this.points, this._bounds);

  factory SeattleMapStreet._fromData(List<dynamic> data) {
    final raw = data[2] as List<dynamic>;
    final points = [
      for (var i = 0; i < raw.length; i += 2)
        GeoPoint((raw[i] as int) / _scale, (raw[i + 1] as int) / _scale),
    ];
    var bounds = (
      south: points.first.latitude,
      west: points.first.longitude,
      north: points.first.latitude,
      east: points.first.longitude,
    );
    for (final point in points.skip(1)) {
      bounds = (
        south: point.latitude < bounds.south ? point.latitude : bounds.south,
        west: point.longitude < bounds.west ? point.longitude : bounds.west,
        north: point.latitude > bounds.north ? point.latitude : bounds.north,
        east: point.longitude > bounds.east ? point.longitude : bounds.east,
      );
    }
    return SeattleMapStreet._(
      SeattleMapKind.values[data[0] as int],
      data[1] as String?,
      points,
      bounds,
    );
  }

  final SeattleMapKind kind;
  final String? name;
  final List<GeoPoint> points;
  final _StreetBounds _bounds;

  Object get _key => (
    kind,
    name,
    points.length,
    points.first.latitude,
    points.first.longitude,
    points.last.latitude,
    points.last.longitude,
    _bounds,
  );
}

typedef _StreetBounds = ({
  double south,
  double west,
  double north,
  double east,
});

const _scale = 1000000;
const _region = (south: 47.40, west: -122.46, north: 47.78, east: -122.12);
const _tile = 0.025;

class SeattleStreetMap {
  SeattleStreetMap._();

  static final shared = SeattleStreetMap._();
  static const attribution = '© OpenStreetMap contributors';
  static final _manifest = AssetManifest.loadFromAssetBundle(rootBundle);

  final _loaded = <String, Future<List<SeattleMapStreet>>>{};

  Future<List<SeattleMapStreet>> load({
    required double latitudeMin,
    required double longitudeMin,
    required double latitudeMax,
    required double longitudeMax,
  }) async {
    if (latitudeMax < _region.south ||
        latitudeMin > _region.north ||
        longitudeMax < _region.west ||
        longitudeMin > _region.east) {
      return const [];
    }
    final bounds = (
      south: latitudeMin.clamp(_region.south, _region.north).toDouble(),
      west: longitudeMin.clamp(_region.west, _region.east).toDouble(),
      north: latitudeMax.clamp(_region.south, _region.north).toDouble(),
      east: longitudeMax.clamp(_region.west, _region.east).toDouble(),
    );
    final available =
        bounds.north - bounds.south > .075 || bounds.east - bounds.west > .10
        ? [await _load('overview')]
        : await Future.wait([
            for (var y = _row(bounds.south); y <= _row(bounds.north); y++)
              for (var x = _col(bounds.west); x <= _col(bounds.east); x++)
                _load('${y}_$x'),
          ]);
    final unique = <Object, SeattleMapStreet>{};
    for (final street in available.expand((tile) => tile)) {
      final area = street._bounds;
      if (area.south <= bounds.north &&
          area.north >= bounds.south &&
          area.west <= bounds.east &&
          area.east >= bounds.west) {
        unique.putIfAbsent(street._key, () => street);
      }
    }
    return unique.values.toList(growable: false);
  }

  Future<List<SeattleMapStreet>> _load(String key) {
    final read = _loaded.remove(key) ?? _readTile(key);
    _loaded[key] = read;
    if (_loaded.length > 32) _loaded.remove(_loaded.keys.first);
    return read;
  }

  Future<List<SeattleMapStreet>> _readTile(String key) async {
    final asset = 'assets/streets/$key.json.gz';
    final manifest = await _manifest;
    if (manifest.getAssetVariants(asset) == null) return const [];
    final bytes = await rootBundle.load(asset);
    final raw =
        jsonDecode(
              utf8.decode(
                const GZipDecoder().decodeBytes(
                  bytes.buffer.asUint8List(
                    bytes.offsetInBytes,
                    bytes.lengthInBytes,
                  ),
                  verify: true,
                ),
              ),
            )
            as List<dynamic>;
    return [
      for (final feature in raw)
        SeattleMapStreet._fromData(feature as List<dynamic>),
    ];
  }

  int _row(double latitude) => ((latitude - _region.south) / _tile).floor();

  int _col(double longitude) => ((longitude - _region.west) / _tile).floor();
}
