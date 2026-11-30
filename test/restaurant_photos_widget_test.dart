import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_app/domain/trip.dart';
import 'package:human_app/features/planner/planner_screens.dart';

void main() {
  testWidgets(
    'displays a bundled image and opens its photos without selecting its trip',
    (tester) async {
      final arrival = DateTime(2026, 11, 30, 12);
      TripPlan plan(String name, {String? photo, bool category = false}) =>
          TripPlan(
            id: name,
            restaurant: Restaurant(
              name: name,
              dish: 'Check menu',
              description: '',
              price: null,
              rating: null,
              photoAsset: photo,
              photoExample: photo != null,
              photoCategoryDefault: category,
            ),
            legs: const [],
            arrival: arrival,
            addedMinutes: 5,
            deadline: arrival,
            origin: 'Westlake',
            destination: 'U District Station',
            isScheduled: true,
          );
      final first = plan(
        'First restaurant',
        photo: 'assets/meal_photos/coffee.jpg',
        category: true,
      );
      final second = plan(
        'Second restaurant',
        photo: 'assets/images/india_taste.jpg',
      );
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
      expect(find.text('Category example'), findsOneWidget);
      expect(find.text('Dish example'), findsOneWidget);
      expect(find.byType(Image), findsNWidgets(2));
      await tester.tap(find.byType(Image).last);
      await tester.pump();

      expect(photosRequested, second);
      expect(selected, isNull);
    },
  );
}
