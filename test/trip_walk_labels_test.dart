import 'package:flutter_test/flutter_test.dart';
import 'package:human_app/domain/trip.dart';

void main() {
  final departure = DateTime.utc(2026, 11, 30, 20);
  TripLeg leg(LegKind kind, int begin, int minutes) => TripLeg(
    kind: kind,
    minutes: minutes,
    departure: departure.add(Duration(minutes: begin)),
    arrival: departure.add(Duration(minutes: begin + minutes)),
  );

  const restaurant = Restaurant(
    name: 'Sizzle & Crunch',
    dish: 'Check the menu',
    description: '',
    price: null,
    rating: null,
  );

  TripPlan plan(List<TripLeg> legs, {int? mealStopAfterLeg}) => TripPlan(
    id: 'walk-labels',
    restaurant: mealStopAfterLeg == null ? null : restaurant,
    legs: legs,
    arrival: legs.last.arrival,
    addedMinutes: 10,
    deadline: departure.add(const Duration(hours: 1)),
    origin: 'Seattle Central Library',
    destination: 'U District Station',
    mealStopAfterLeg: mealStopAfterLeg,
  );

  test('labels two equal walks by their destinations around lunch', () {
    final route = plan([
      leg(LegKind.walk, 0, 6),
      leg(LegKind.transit, 7, 12),
      leg(LegKind.walk, 19, 5),
      leg(LegKind.walk, 54, 5),
    ], mealStopAfterLeg: 3);
    expect(route.walkLabel(0), 'Walk');
    expect(route.walkLabel(2), 'Walk to lunch');
    expect(route.walkLabel(3), 'Walk to destination');
    expect(route.walkMinutes, 16);
  });

  test('shows the onward walk purpose when a ride follows lunch', () {
    final route = plan([
      leg(LegKind.walk, 0, 5),
      leg(LegKind.walk, 35, 5),
      leg(LegKind.bus, 42, 8),
      leg(LegKind.walk, 50, 5),
    ], mealStopAfterLeg: 1);
    expect(route.walkLabel(0), 'Walk to lunch');
    expect(route.walkLabel(1), 'Walk to transit');
    expect(route.walkLabel(3), 'Walk');
    expect(plan([leg(LegKind.walk, 0, 5)]).walkLabel(0), 'Walk');
  });
}
