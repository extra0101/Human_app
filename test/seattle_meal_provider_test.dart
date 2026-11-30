import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_app/data/seattle/seattle_meal_provider.dart';
import 'package:human_app/domain/trip.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'plans a real Seattle route and replans across actual nearby venues',
    () async {
      final provider = SeattleMealProvider.shared;
      final networkAsset = await rootBundle.load(
        'assets/service/seattle.json.gz',
      );
      final decoded =
          jsonDecode(
                utf8.decode(gzip.decode(networkAsset.buffer.asUint8List())),
              )
              as Map<String, dynamic>;
      final start =
          (decoded['network'] as Map<String, dynamic>)['serviceStart'] as int;
      final origin = (await provider.stopSuggestions('Westlake Station')).first;
      final destination = (await provider.stopSuggestions(
        'Northgate Station',
      )).first;
      final departure = seattleWallTime(
        start ~/ 10000,
        (start ~/ 100) % 100,
        start % 100 + 1,
        11,
        0,
      );
      final request = TripRequest(
        origin: origin.name,
        originId: origin.id,
        destination: destination.name,
        destinationId: destination.id,
        departure: departure,
        deadline: departure.add(const Duration(hours: 3)),
      );
      final direct = await provider.normal(request);
      expect(direct, isNotNull);
      expect(direct!.source, TripSource.seattle);
      expect(
        direct.legs.any((leg) => leg.isTransit && leg.boardStop != null),
        isTrue,
      );
      const limits = MealFilters(maxWalk: 35, maxAdded: 50);
      final plans = await provider.search(request, limits);
      expect(plans.length, greaterThan(1));
      for (final plan in plans) {
        expect(plan.fitsDeadline, isTrue);
        expect(plan.walkMinutes, lessThanOrEqualTo(limits.maxWalk));
        expect(plan.addedMinutes, lessThanOrEqualTo(limits.maxAdded));
        expect(plan.restaurant!.location, isNotNull);
        expect(plan.restaurant!.menuVerified, isFalse);
        expect(plan.restaurant!.price, isNull);
        expect(plan.mealStopAfterLeg, isNotNull);
      }
      final alternate = await provider.replan(
        request,
        limits,
        excludedPlanIds: [plans.first.id],
      );
      expect(alternate, isNotEmpty);
      expect(alternate.map((plan) => plan.id), isNot(contains(plans.first.id)));
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
