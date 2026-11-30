import 'package:flutter/material.dart';

import '../../data/live/live_route_provider.dart';
import '../../data/seattle/seattle_meal_provider.dart';
import '../../domain/trip.dart';
import 'planner_flow.dart';
import 'planner_forms.dart';
import 'planner_links.dart';

export 'planner_flow.dart' show PlannerFlow;

Future<void> openTripForm(
  BuildContext context, {
  required bool useSeattle,
}) async {
  final seattle = useSeattle ? SeattleMealProvider.shared : null;
  final departure = DateTime.now().add(const Duration(minutes: 5));
  final localStart = useSeattle ? inSeattleTime(departure) : departure;
  final request = await editLiveTrip(
    context,
    TripRequest(
      origin: '',
      destination: '',
      departure: localStart,
      deadline: localStart.add(const Duration(hours: 3)),
    ),
    seattle: seattle,
    directionsOnly: !useSeattle && !LiveRouteProvider.isConfigured,
  );
  if (request == null || !context.mounted) return;
  if (!useSeattle && !LiveRouteProvider.isConfigured) {
    await openExternal(
      context,
      tripDirections(request.origin, request.destination),
    );
    return;
  }
  await Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => PlannerFlow(
        initialRequest: request,
        initialProvider: seattle ?? LiveRouteProvider(),
      ),
    ),
  );
}
