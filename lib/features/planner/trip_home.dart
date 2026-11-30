import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../data/live/live_route_config.dart';
import '../study/study_screen.dart' deferred as research show StudyScreen;
import 'home_planning.dart' deferred as planning;

enum _HomeDestination { seattle, google, example, research }

class TripHome extends StatefulWidget {
  const TripHome({super.key});

  @override
  State<TripHome> createState() => _TripHomeState();
}

class _TripHomeState extends State<TripHome> {
  bool _loading = false;

  Future<void> _open(_HomeDestination destination) async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      await Future.wait<void>([
        planning.loadLibrary(),
        if (destination == _HomeDestination.research) research.loadLibrary(),
      ]);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not open this screen. Try again.'),
          ),
        );
      }
      return;
    } finally {
      if (mounted) setState(() => _loading = false);
    }
    if (!mounted) return;
    switch (destination) {
      case _HomeDestination.seattle:
      case _HomeDestination.google:
        await planning.openTripForm(
          context,
          useSeattle: destination == _HomeDestination.seattle,
        );
      case _HomeDestination.example:
        await Navigator.of(
          context,
        ).push<void>(MaterialPageRoute(builder: (_) => planning.PlannerFlow()));
      case _HomeDestination.research:
        await Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (context) => research.StudyScreen(
              openTrial: (trial) => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => planning.PlannerFlow(trial: trial),
                ),
              ),
            ),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Eat Mode'),
      bottom: _loading
          ? const PreferredSize(
              preferredSize: Size.fromHeight(2),
              child: LinearProgressIndicator(
                minHeight: 2,
                semanticsLabel: 'Opening screen',
              ),
            )
          : null,
    ),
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
                      'Enter an address or place to find transit and meal stops in the Seattle area.',
                    ),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: () => _open(_HomeDestination.seattle),
                        icon: const Icon(Icons.route_outlined),
                        label: const Text('Plan a trip'),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => _open(_HomeDestination.google),
                icon: const Icon(Icons.map_outlined),
                label: Text(
                  hasLiveRouteProvider
                      ? 'Plan with Google Maps data'
                      : 'Open a trip in Google Maps',
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: 18),
              const Divider(),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => _open(_HomeDestination.example),
                child: const Text('Part 3 example'),
              ),
              TextButton(
                onPressed: () => _open(_HomeDestination.research),
                child: const Text('Research tools'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
