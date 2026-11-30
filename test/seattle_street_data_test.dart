import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_app/data/seattle/street_map.dart';
import 'package:human_app/data/seattle/walking_network.dart';
import 'package:human_app/domain/trip.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const stadium = GeoPoint(47.650342, -122.301643);
  const mechanicalEngineering = GeoPoint(47.653653, -122.304790);

  test('routes the UW campus walk along mapped pedestrian edges', () async {
    final bytes = await rootBundle.load(SeattleWalkingNetwork.assetPath);
    final network = SeattleWalkingNetwork.fromGzipBytes(
      bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
    );
    final route = network.route(
      stadium,
      mechanicalEngineering,
      maxMeters: 1500,
    );
    expect(route, isNotNull);
    expect(route!.path.length, greaterThan(5));
    expect(route.meters, inInclusiveRange(430, 1200));
    expect(route.path.first.latitude, lessThan(route.path.last.latitude));

    final [inbound, beyondLimit] = network.routesFrom(
      mechanicalEngineering,
      [stadium, const GeoPoint(47.61, -122.34)],
      maxMeters: 1500,
      reverse: true,
    );
    expect(inbound?.meters, closeTo(route.meters, .01));
    expect(inbound!.path.first.latitude, lessThan(inbound.path.last.latitude));
    expect(beyondLimit, isNull);
    expect(
      network.route(stadium, mechanicalEngineering, maxMeters: 200),
      isNull,
    );
    final sidewalk = route.path.first;
    final adjacent = GeoPoint(sidewalk.latitude + .00001, sidewalk.longitude);
    final shortWalk = network.route(sidewalk, adjacent, maxMeters: 30);
    expect(shortWalk?.meters, inInclusiveRange(.5, 10));
    expect(shortWalk?.path, isNotEmpty);
  });

  test('includes recognizable real streets around the UW walk', () async {
    final streets = await SeattleStreetMap.shared.load(
      latitudeMin: 47.648,
      longitudeMin: -122.308,
      latitudeMax: 47.657,
      longitudeMax: -122.298,
    );
    expect(streets, isNotEmpty);
    expect(
      streets.any((street) => street.name?.contains('Stevens Way') ?? false),
      isTrue,
    );
    expect(streets.any((street) => street.kind == SeattleMapKind.path), isTrue);
  });
}
