import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_app/domain/trip.dart';
import 'package:human_app/features/planner/planner_screens.dart';

void main() {
  testWidgets(
    'opens photos for the tapped restaurant without selecting its trip',
    (tester) async {
      final arrival = DateTime(2026, 11, 30, 12);
      TripPlan plan(String name) => TripPlan(
        id: name,
        restaurant: Restaurant(
          name: name,
          dish: 'Check menu',
          description: '',
          price: null,
          rating: null,
        ),
        legs: const [],
        arrival: arrival,
        addedMinutes: 5,
        deadline: arrival,
        origin: 'Westlake',
        destination: 'U District Station',
        isScheduled: true,
      );
      final first = plan('First restaurant');
      final second = plan('Second restaurant');
      TripPlan? photosRequested;
      TripPlan? selected;

      await tester.pumpWidget(
        MaterialApp(
          home: ShortlistScreen(
            plans: [first, second],
            selected: first,
            filters: const MealFilters(),
            onSelect: (plan) => selected = plan,
            onPreview: () {},
            onEditFilters: () {},
            onMenu: () {},
            onCompare: () {},
            onBack: () {},
            onPhotos: (plan) => photosRequested = plan,
          ),
        ),
      );
      await tester.tap(find.text('Photos').last);
      await tester.pump();

      expect(photosRequested, second);
      expect(selected, isNull);
    },
  );
}
