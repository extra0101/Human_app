import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_app/data/seattle/seattle_meal_provider.dart';
import 'package:human_app/data/seattle/scheduled_network.dart';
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
      final origin = (await provider.locationSuggestions(
        'Westlake Station',
      )).first;
      final destination = (await provider.locationSuggestions(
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
      final ride = direct.legs.firstWhere((leg) => leg.isTransit);
      expect(ride.boardPoint, isNotNull);
      expect(ride.exitPoint, isNotNull);
      expect(ride.path.length, greaterThan(2));
      expect(ride.fare, r'$3');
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
      final vegan = await provider.search(
        request,
        const MealFilters(diet: 'Vegan', maxWalk: 35, maxAdded: 50),
      );
      expect(vegan, isNotEmpty);
      expect(
        vegan.map((plan) => plan.restaurant!.dish),
        everyElement('Vegan options listed'),
      );
      expect(
        vegan.map((plan) => plan.restaurant!.menuVerified),
        everyElement(isFalse),
      );

      final address = (await provider.locationSuggestions(
        '1000 4th Ave, Seattle',
      )).first;
      final ud = (await provider.locationSuggestions('ud')).single;
      expect(address.isAddress, isTrue);
      expect(address.name, contains('1000'));
      expect(ud.name.toLowerCase(), contains('district'));
      final addressTrip = await provider.normal(
        TripRequest(
          origin: address.name,
          originId: address.id,
          originPoint: address.location,
          destination: ud.name,
          destinationId: ud.id,
          destinationPoint: ud.location,
          departure: departure,
          deadline: departure.add(const Duration(hours: 3)),
        ),
      );
      expect(addressTrip, isNotNull);
      expect(addressTrip!.origin, address.name);
      expect(addressTrip.legs.first.kind, LegKind.walk);
      final accessPath = addressTrip.legs.first.path;
      expect(accessPath.length, greaterThan(1));
      expect(
        SeattleScheduledNetwork.distanceMetres(
          accessPath.first,
          address.location,
        ),
        lessThan(130),
      );

      final stadium = (await provider.locationSuggestions('uw stadium')).single;
      final engineering = (await provider.locationSuggestions(
        'uw mechanical buiding',
      )).single;
      final campusTrip = await provider.normal(
        TripRequest(
          origin: stadium.name,
          originId: stadium.id,
          originPoint: stadium.location,
          destination: engineering.name,
          destinationId: engineering.id,
          destinationPoint: engineering.location,
          departure: departure,
          deadline: departure.add(const Duration(hours: 1)),
        ),
      );
      expect(campusTrip, isNotNull);
      expect(campusTrip!.origin, 'Husky Stadium');
      expect(campusTrip.destination, 'Mechanical Engineering Building');
      expect(campusTrip.legs, isNotEmpty);
      expect(campusTrip.legs.every((leg) => leg.kind == LegKind.walk), isTrue);
      expect(campusTrip.walkMinutes, greaterThan(0));
      expect(campusTrip.legs.single.path.length, greaterThan(5));
      expect(await provider.locationSuggestions('Nasai Teriyaki'), isNotEmpty);
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
