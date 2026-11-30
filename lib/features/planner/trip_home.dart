import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../data/live/live_route_provider.dart';
import '../../data/seattle/seattle_meal_provider.dart';
import '../../domain/trip.dart';
import '../study/study_screen.dart';
import 'planner_flow.dart';
import 'planner_forms.dart';
import 'trip_details.dart';

class TripHome extends StatelessWidget {
  const TripHome({super.key});

  Future<void> _plan(BuildContext context, {bool useSeattle = true}) async {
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
        transitDirections(request.origin, request.destination),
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

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Eat Mode')),
    body: SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 580),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
            children: [
              Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  color: mint,
                  borderRadius: BorderRadius.circular(17),
                ),
                child: Column(
                  spacing: 12,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.restaurant_outlined,
                      color: teal,
                      size: 32,
                    ),
                    Text(
                      'Find food along your trip',
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                    const Text(
                      'Plan a transit trip in the Seattle area and see meal stops that fit your schedule.',
                    ),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: () => _plan(context),
                        icon: const Icon(Icons.route_outlined),
                        label: const Text('Plan a trip'),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => _plan(context, useSeattle: false),
                icon: const Icon(Icons.map_outlined),
                label: Text(
                  LiveRouteProvider.isConfigured
                      ? 'Plan with Google Maps data'
                      : 'Open a trip in Google Maps',
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: 18),
              const Divider(),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(builder: (_) => const PlannerFlow()),
                ),
                child: const Text('Part 3 example'),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (context) => StudyScreen(
                      openTrial: (trial) => Navigator.of(context).push<void>(
                        MaterialPageRoute(
                          builder: (_) => PlannerFlow(trial: trial),
                        ),
                      ),
                    ),
                  ),
                ),
                child: const Text('Research tools'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
