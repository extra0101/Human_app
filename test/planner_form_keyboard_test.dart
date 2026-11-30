import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_app/data/seattle/address_search.dart';
import 'package:human_app/data/seattle/seattle_meal_provider.dart';
import 'package:human_app/domain/trip.dart';
import 'package:human_app/features/planner/planner_forms.dart';

class _PlaceLookup extends Fake implements SeattleMealProvider {
  _PlaceLookup({this.failFirst = false});

  final bool failFirst;
  var attempts = 0;

  static const stadium = SeattleLocation(
    id: 'stadium',
    name: 'Husky Stadium',
    location: GeoPoint(47.650342, -122.301643),
    isAddress: false,
  );
  static const engineering = SeattleLocation(
    id: 'engineering',
    name: 'Mechanical Engineering Building',
    location: GeoPoint(47.653653, -122.304790),
    isAddress: false,
  );

  @override
  Future<List<SeattleLocation>> locationSuggestions(String query) async {
    if (attempts++ == 0 && failFirst) {
      throw const SeattlePlanningException('Place data unavailable');
    }
    return switch (query) {
      'uw stadium' => [stadium],
      'uw mechanical buiding' => [engineering],
      'uw' => [stadium, engineering],
      _ => [],
    };
  }
}

Future<void> _openForm(
  WidgetTester tester,
  ValueChanged<TripRequest?> onResult, {
  SeattleMealProvider? lookup,
}) async {
  final departure = DateTime.now().add(const Duration(minutes: 30));
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async => onResult(
              await editLiveTrip(
                context,
                TripRequest(
                  origin: '',
                  destination: '',
                  departure: departure,
                  deadline: departure.add(const Duration(hours: 1)),
                ),
                seattle: lookup ?? _PlaceLookup(),
              ),
            ),
            child: const Text('Open trip form'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open trip form'));
  await tester.pumpAndSettle();
}

void main() {
  final origin = find.byType(TextField).at(0);
  final destination = find.byType(TextField).at(1);

  testWidgets('keyboard actions resolve both endpoints and submit the trip', (
    tester,
  ) async {
    TripRequest? trip;
    await _openForm(tester, (result) => trip = result);

    await tester.enterText(origin, 'uw stadium');
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(origin).controller?.text, 'Husky Stadium');
    expect(tester.widget<TextField>(destination).focusNode?.hasFocus, isTrue);

    tester.testTextInput.enterText('uw mechanical buiding');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(trip?.origin, 'Husky Stadium');
    expect(trip?.destination, 'Mechanical Engineering Building');
  });

  testWidgets('Tab and Enter reach and select an address suggestion', (
    tester,
  ) async {
    await _openForm(tester, (_) {});

    await tester.enterText(origin, 'uw');
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pumpAndSettle();
    expect(find.text('Husky Stadium'), findsOneWidget);
    expect(find.text('Mechanical Engineering Building'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(find.text('Husky Stadium'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    expect(tester.widget<TextField>(origin).controller?.text, 'Husky Stadium');
    expect(tester.widget<TextField>(destination).focusNode?.hasFocus, isTrue);
  });

  testWidgets('retries the same search after a transient failure', (
    tester,
  ) async {
    final lookup = _PlaceLookup(failFirst: true);
    await _openForm(tester, (_) {}, lookup: lookup);
    await tester.enterText(origin, 'uw');
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pumpAndSettle();
    expect(find.text('Retry place search'), findsOneWidget);

    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.pumpAndSettle();
    expect(lookup.attempts, 2);
    expect(find.text('Husky Stadium'), findsOneWidget);
    expect(find.text('Mechanical Engineering Building'), findsOneWidget);
    expect(tester.widget<TextField>(origin).controller?.text, 'uw');
  });
}
