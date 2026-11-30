import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_app/features/planner/meal_filters_button.dart';
import 'package:human_app/main.dart';

void main() {
  testWidgets('keeps trip controls visible with large text on a narrow phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(const HumanApp());
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Part 3 example'), 160);
    await tester.tap(find.text('Part 3 example'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Eat Mode'), 180);
    await tester.tap(find.text('Eat Mode'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Preview trip'));
    await tester.pumpAndSettle();
    expect(find.text('Normal route').hitTestable(), findsOneWidget);
    expect(find.text('Start').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('plans a meal, restores filters and recovers from a closure', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const HumanApp());
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Part 3 example'), 160);
    await tester.tap(find.text('Part 3 example'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eat Mode'));
    await tester.pumpAndSettle();
    expect(find.text('India Taste'), findsOneWidget);
    expect(find.text('Taste of Xi’an'), findsOneWidget);

    await tester.tap(find.text('Preview trip'));
    await tester.pumpAndSettle();
    expect(find.text('Arrive 1:00 PM'), findsOneWidget);
    expect(find.text('24 min walk'), findsOneWidget);
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
    expect(find.text('Trip started'), findsOneWidget);
    expect(find.text('After lunch · Bus 72 at 12:35 PM'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Simulate a disruption'), 250);
    await tester.tap(find.text('Simulate a disruption'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Restaurant closed'));
    await tester.pumpAndSettle();
    expect(find.text('India Taste'), findsOneWidget);
    expect(find.text('Taste of Xi’an'), findsNothing);
    await tester.tap(find.text('Preview trip'));
    await tester.pumpAndSettle();
    expect(find.text('Arrive 12:47 PM'), findsOneWidget);
  });

  testWidgets('can recover from an empty shortlist by editing the budget', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const HumanApp());
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Part 3 example'), 160);
    await tester.tap(find.text('Part 3 example'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eat Mode'));
    await tester.pumpAndSettle();

    final filterButton = find.byType(MealFiltersButton);
    expect(filterButton.hitTestable(), findsOneWidget);
    expect(tester.getSize(filterButton).height, greaterThanOrEqualTo(54));
    await tester.tap(filterButton);
    await tester.pumpAndSettle();
    final allergy = find.widgetWithText(TextFormField, 'Allergy note');
    await tester.enterText(allergy, 'Peanuts');
    final field = find.widgetWithText(TextFormField, 'Budget per person');
    await tester.enterText(field, '15');
    final apply = find.text('Apply filters');
    await tester.ensureVisible(apply);
    await tester.tap(apply);
    await tester.pumpAndSettle();
    expect(find.text('No matching meal stops'), findsOneWidget);

    await tester.tap(find.text('Edit filters'));
    await tester.pumpAndSettle();
    expect(find.text('Peanuts'), findsOneWidget);
    await tester.enterText(field, '30');
    await tester.ensureVisible(apply);
    await tester.tap(apply);
    await tester.pumpAndSettle();
    expect(find.text('India Taste'), findsOneWidget);
    expect(find.text('Taste of Xi’an'), findsOneWidget);
    await tester.ensureVisible(find.text('Note added'));
    expect(find.text('Note added'), findsOneWidget);
    await tester.tap(find.text('Preview trip'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Peanuts'));
    expect(find.text('Peanuts'), findsOneWidget);
  });

  testWidgets('keeps the Part 3 trip controls adjacent to large desktop text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1320, 950);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const HumanApp());
    await tester.tap(find.text('Part 3 example'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eat Mode'));
    await tester.pumpAndSettle();

    final arrival = find.text('Arrive 1:00 PM');
    final preview = find.widgetWithText(FilledButton, 'Preview trip');
    expect(
      tester.widget<Text>(arrival).style?.fontSize,
      greaterThanOrEqualTo(22),
    );
    expect(
      tester.getTopLeft(preview).dy - tester.getBottomLeft(arrival).dy,
      inInclusiveRange(0, 32),
    );
    await tester.tap(preview);
    await tester.pumpAndSettle();

    final addedTravel = find.text('+25 min travel');
    final start = find.widgetWithText(FilledButton, 'Start');
    expect(
      tester.widget<Text>(arrival).style?.fontSize,
      greaterThanOrEqualTo(34),
    );
    expect(
      tester.getTopLeft(start).dy - tester.getBottomLeft(addedTravel).dy,
      inInclusiveRange(0, 40),
    );
  });

  testWidgets('edits the diet and budget directly from the shortlist', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const HumanApp());
    await tester.scrollUntilVisible(find.text('Part 3 example'), 160);
    await tester.tap(find.text('Part 3 example'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eat Mode'));
    await tester.pumpAndSettle();

    final vegetarian = find.widgetWithText(OutlinedButton, 'Vegetarian');
    await tester.scrollUntilVisible(vegetarian.hitTestable(), 120);
    await tester.tap(vegetarian);
    await tester.pumpAndSettle();
    final anyDiet = find.widgetWithText(RadioListTile<String>, 'Any diet');
    expect(
      find.widgetWithText(RadioListTile<String>, 'Vegetarian'),
      findsOneWidget,
    );
    expect(find.widgetWithText(RadioListTile<String>, 'Vegan'), findsOneWidget);
    expect(find.byType(TextFormField), findsNothing);
    await tester.tap(anyDiet);
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<RadioGroup<String>>(find.byType(RadioGroup<String>))
          .groupValue,
      'Any diet',
    );
    await tester.tap(find.text('Apply filters'));
    await tester.pumpAndSettle();
    final anyDietTile = find.widgetWithText(OutlinedButton, 'Any diet');
    await tester.scrollUntilVisible(anyDietTile.hitTestable(), 120);
    expect(anyDietTile, findsOneWidget);

    final budgetTile = find.widgetWithText(OutlinedButton, r'$30 max');
    await tester.scrollUntilVisible(budgetTile.hitTestable(), 120);
    await tester.tap(budgetTile);
    await tester.pumpAndSettle();
    expect(find.byType(TextFormField), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), '25');
    await tester.tap(find.text('Apply filters'));
    await tester.pumpAndSettle();
    expect(find.text('India Taste'), findsOneWidget);
    expect(find.text('Taste of Xi’an'), findsNothing);
    final updatedBudget = find.widgetWithText(OutlinedButton, r'$25 max');
    await tester.scrollUntilVisible(updatedBudget.hitTestable(), 120);
    expect(anyDietTile, findsOneWidget);
    expect(updatedBudget, findsOneWidget);
  });
}
