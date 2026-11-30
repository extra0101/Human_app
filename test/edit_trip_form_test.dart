import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_app/app/theme.dart';
import 'package:human_app/domain/trip.dart';
import 'package:human_app/features/planner/planner_forms.dart';

void main() {
  testWidgets('edits route and meal options across the trip tabs', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    const stadium = GeoPoint(47.650342, -122.301643);
    const engineering = GeoPoint(47.653653, -122.304790);
    final departure = DateTime.now().add(const Duration(minutes: 30));
    final deadline = departure.add(const Duration(hours: 1));
    final initial = TripRequest(
      origin: 'Husky Stadium',
      destination: 'Mechanical Engineering Building',
      departure: departure,
      deadline: deadline,
      originId: 'stadium',
      destinationId: 'engineering',
      originPoint: stadium,
      destinationPoint: engineering,
    );
    ({TripRequest request, MealFilters filters})? edited;
    await tester.pumpWidget(
      MaterialApp(
        theme: eatModeTheme(),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                edited = await editExistingTrip(
                  context,
                  initial,
                  const MealFilters(maxPrice: 35),
                );
              },
              child: const Text('Open editing'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open editing'));
    await tester.pumpAndSettle();
    expect(find.text('Edit trip'), findsOneWidget);
    expect(find.text('Route').hitTestable(), findsOneWidget);
    expect(find.text('Timing').hitTestable(), findsOneWidget);
    expect(find.text('Meal options').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Swap start and destination'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextFormField>(find.byType(TextFormField).first)
          .controller
          ?.text,
      'Mechanical Engineering Building',
    );

    await tester.tap(find.text('Timing'));
    await tester.pumpAndSettle();
    expect(find.text('Leave').hitTestable(), findsOneWidget);
    expect(find.text('Arrive by').hitTestable(), findsOneWidget);

    await tester.tap(find.text('Meal options'));
    await tester.pumpAndSettle();
    expect(find.textContaining(r'Up to $35'), findsOneWidget);
    final editFilters = find.text('Edit meal filters');
    await tester.ensureVisible(editFilters);
    await tester.tap(editFilters);
    await tester.pumpAndSettle();
    final budget = find.widgetWithText(TextFormField, 'Budget per person');
    await tester.ensureVisible(budget);
    await tester.enterText(budget, '27');
    final applyFilters = find.text('Apply filters');
    await tester.ensureVisible(applyFilters);
    await tester.tap(applyFilters);
    await tester.pumpAndSettle();
    expect(find.textContaining(r'Up to $27'), findsOneWidget);

    final save = find.text('Save trip');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(edited?.request.originId, 'engineering');
    expect(edited?.request.destinationId, 'stadium');
    expect(edited?.request.originPoint, same(engineering));
    expect(edited?.request.destinationPoint, same(stadium));
    expect(edited?.request.departure, departure);
    expect(edited?.request.deadline, deadline);
    expect(edited?.filters.maxPrice, 27);
    expect(tester.takeException(), isNull);
  });
}
