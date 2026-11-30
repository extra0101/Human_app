import 'package:flutter_test/flutter_test.dart';
import 'package:human_app/data/demo_route_provider.dart';
import 'package:human_app/domain/trip.dart';

void main() {
  test(
    'Part 3 fixtures reproduce the normal route and observed trip values',
    () async {
      const demo = DemoRouteProvider();
      expect(tripTime((await demo.normal(demoTrip)).arrival), '12:05 PM');
      final plans = await demo.search(demoTrip, const MealFilters());
      expect(plans.map((p) => p.id), ['india', 'xian']);
      expect(
        await demo.search(demoTrip, const MealFilters(diet: 'Vegan')),
        isEmpty,
      );
      final india = plans.first;
      final xian = plans.last;
      expect(
        (india.walkMinutes, india.addedMinutes, tripTime(india.arrival)),
        (14, 12, '12:47 PM'),
      );
      expect(
        (xian.walkMinutes, xian.addedMinutes, tripTime(xian.arrival)),
        (24, 25, '1:00 PM'),
      );
      expect(xian.legs.map((leg) => leg.minutes), [10, 35, 8, 6, 25]);
      expect(xian.legs.where((leg) => leg.isTransit).map((leg) => leg.fare), [
        '\$3',
        '\$0',
      ]);
      expect(xian.nextAfterMeal?.label, 'Bus 72');
    },
  );

  test(
    'missed connection and restaurant closure preserve all active limits',
    () {
      for (final studyCase in ['A', 'B']) {
        final demo = DemoRouteProvider(caseLabel: studyCase);
        final missed = demo.eligiblePlans(
          demoTrip,
          const MealFilters(),
          missedId: 'xian',
        );
        final xian = missed.singleWhere((plan) => plan.id == 'xian');
        expect(xian.addedMinutes, 30);
        expect(tripTime(xian.arrival), '1:05 PM');
        final closed = demo.eligiblePlans(
          demoTrip,
          const MealFilters(),
          closedId: 'xian',
        );
        expect(closed.map((p) => p.id), ['india']);
        expect(
          demo.eligiblePlans(demoTrip, const MealFilters(maxPrice: 15)),
          isEmpty,
        );
      }
    },
  );
}
