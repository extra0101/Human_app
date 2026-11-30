import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../data/demo_route_provider.dart';
import '../../data/live/live_route_provider.dart';
import '../../domain/trip.dart';
import '../study/study_screen.dart';
import 'planner_forms.dart';
import 'planner_screens.dart';
import 'trip_details.dart';

enum _Stage { home, shortlist, menu, compare, preview, confirmation }

class PlannerFlow extends StatefulWidget {
  const PlannerFlow({super.key, this.trial});

  final StudyTrial? trial;

  @override
  State<PlannerFlow> createState() => _PlannerFlowState();
}

class _PlannerFlowState extends State<PlannerFlow> {
  _Stage stage = _Stage.home;
  _Stage menuParent = _Stage.shortlist;
  _Stage shortlistParent = _Stage.home;
  late final demo = DemoRouteProvider(
    caseLabel: widget.trial?.caseLabel ?? 'A',
  );
  MealFilters filters = const MealFilters();
  TripRequest request = demoTrip;
  TripPlan? normal;
  TripPlan? selected;
  TripPlan? started;
  List<TripPlan> plans = const [];
  DemoDisruption disruption = DemoDisruption.none;
  String? closedId;
  String? missedId;
  String? problem;
  bool afterLunch = false;
  bool isLive = false;
  bool loading = false;
  int requestVersion = 0;

  bool get standard => widget.trial?.workflow == StudyWorkflow.standard;
  bool get inStudy => widget.trial != null;

  @override
  void initState() {
    super.initState();
    normal = null;
    _loadNormal();
    final trial = widget.trial;
    if (trial?.experiment == StudyExperiment.recovery) {
      final initial = demo
          .allPlans(request, filters)
          .firstWhere((plan) => plan.id == 'xian');
      started = initial;
      selected = initial;
      stage = _Stage.confirmation;
      disruption = trial!.disruption == StudyDisruption.restaurantClosure
          ? DemoDisruption.restaurantClosure
          : DemoDisruption.missedConnection;
    }
  }

  void _show(_Stage screen) => setState(() => stage = screen);

  void _back() {
    widget.trial?.recordBacktrack();
    switch (stage) {
      case _Stage.home:
        if (inStudy) Navigator.of(context).pop();
      case _Stage.shortlist:
        _show(shortlistParent);
      case _Stage.menu:
        _show(menuParent);
      case _Stage.compare:
      case _Stage.preview:
        _show(_Stage.shortlist);
      case _Stage.confirmation:
        _show(
          disruption != DemoDisruption.none || selected == null
              ? _Stage.home
              : _Stage.preview,
        );
    }
  }

  Future<void> _loadNormal() async {
    final version = requestVersion;
    try {
      final route = await (isLive ? LiveRouteProvider() : demo).normal(request);
      if (mounted && version == requestVersion) {
        setState(() {
          normal = route;
          if (isLive) {
            problem = route == null
                ? 'No transit route found for this trip.'
                : null;
          }
        });
      }
    } on Exception {
      if (mounted && version == requestVersion) {
        setState(
          () => problem =
              'Live transit is unavailable. Try again or use the study scenario.',
        );
      }
    }
  }

  Future<void> _openWorkflow() async {
    shortlistParent = _Stage.home;
    widget.trial?.recordFirstAction(
      standard ? 'Restaurant search' : 'Eat Mode',
    );
    if (!standard) widget.trial?.recordEatModeOpened();
    await _refresh();
  }

  Future<void> _refresh() async {
    final version = ++requestVersion;
    final lastId = selected?.id;
    setState(() {
      stage = _Stage.shortlist;
      loading = true;
      problem = null;
    });
    try {
      final matches = isLive
          ? await LiveRouteProvider().replan(
              request,
              filters,
              excludedPlanIds: [?closedId],
            )
          : standard
          ? demo.allPlans(
              request,
              filters,
              closedId: closedId,
              missedId: missedId,
            )
          : demo.eligiblePlans(
              request,
              filters,
              closedId: closedId,
              missedId: missedId,
            );
      if (!mounted || version != requestVersion) return;
      setState(() {
        plans = matches;
        selected =
            matches.where((plan) => plan.id == lastId).firstOrNull ??
            matches.where((plan) => plan.id == 'xian').firstOrNull ??
            matches.firstOrNull;
        loading = false;
      });
    } on Exception {
      if (!mounted || version != requestVersion) return;
      setState(() {
        plans = const [];
        selected = null;
        loading = false;
        problem =
            'Live routes could not load. Check your connection and try again.';
      });
    }
  }

  Future<void> _editFilters() async {
    final next = await editMeals(context, filters);
    if (next == null || !mounted) return;
    setState(() => filters = next);
    if (stage != _Stage.home) await _refresh();
  }

  Future<void> _openLiveTrip() async {
    if (!LiveRouteProvider.isConfigured) {
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Connect live trip data'),
          content: const Text(
            'This build contains the study scenario. Use a configured Human_app server to plan a live trip.',
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      return;
    }
    final now = DateTime.now().add(const Duration(minutes: 5));
    final liveRequest = isLive
        ? request
        : TripRequest(
            origin: 'Seattle-Tacoma International Airport',
            destination: 'Shoreline, WA',
            departure: now,
            deadline: now.add(const Duration(hours: 3)),
          );
    final next = await editLiveTrip(context, liveRequest);
    if (next == null || !mounted) return;
    ++requestVersion;
    setState(() {
      request = next;
      isLive = true;
      problem = null;
      normal = null;
      selected = null;
      closedId = null;
      missedId = null;
      disruption = DemoDisruption.none;
    });
    await _loadNormal();
  }

  void _useStudyScenario() {
    ++requestVersion;
    setState(() {
      request = demoTrip;
      isLive = false;
      problem = null;
      normal = null;
      selected = null;
      closedId = null;
      missedId = null;
      disruption = DemoDisruption.none;
    });
    _loadNormal();
  }

  void _menu() {
    menuParent = stage;
    _show(_Stage.menu);
  }

  Future<void> _start() async {
    final plan = selected;
    if (plan == null) return;
    if (!standard && !plan.fitsDeadline) return;
    if (plan.isLive && !plan.restaurant!.menuVerified) {
      final verified = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Check the restaurant'),
          content: const Text(
            'Confirm its hours, menu and price with the restaurant before starting this trip.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Menu details'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('I checked'),
            ),
          ],
        ),
      );
      if (!mounted || verified == null) return;
      if (!verified) {
        _menu();
        return;
      }
    }
    setState(() {
      started = plan;
      shortlistParent = _Stage.home;
      afterLunch = false;
      disruption = DemoDisruption.none;
      stage = _Stage.confirmation;
    });
  }

  void _restoreNormal() {
    setState(() {
      stage = _Stage.home;
      shortlistParent = _Stage.home;
      started = null;
      selected = null;
      disruption = DemoDisruption.none;
    });
    if (normal == null) _loadNormal();
  }

  Future<void> _report(bool closure) async {
    final plan = started;
    if (plan == null) return;
    if (isLive) {
      final now = DateTime.now().add(const Duration(minutes: 2));
      if (!request.deadline.isAfter(now)) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Choose a new arrival limit from the live trip screen.',
            ),
          ),
        );
        return;
      }
      final next = await editLiveTrip(
        context,
        TripRequest(
          origin: request.origin,
          destination: request.destination,
          departure: now,
          deadline: request.deadline,
        ),
      );
      if (next == null || !mounted) return;
      request = next;
      normal = null;
    }
    setState(() {
      shortlistParent = _Stage.confirmation;
      disruption = closure
          ? DemoDisruption.restaurantClosure
          : DemoDisruption.missedConnection;
      if (closure) {
        closedId = plan.id;
      } else {
        missedId = plan.id;
      }
    });
    await _refresh();
  }

  Future<void> _openStudy() => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (context) => StudyScreen(
        openTrial: (trial) => Navigator.of(context).push<void>(
          MaterialPageRoute(builder: (context) => PlannerFlow(trial: trial)),
        ),
      ),
    ),
  );

  Widget _home() => _InfoPage(
    title: 'Normal route',
    onBack: inStudy ? _back : null,
    children: [
      _ModeLine(isLive: isLive),
      const SizedBox(height: 14),
      Text(request.origin, style: Theme.of(context).textTheme.headlineMedium),
      const Padding(
        padding: EdgeInsets.symmetric(vertical: 3),
        child: Icon(Icons.south, color: teal),
      ),
      Text(
        request.destination,
        style: Theme.of(context).textTheme.headlineMedium,
      ),
      const SizedBox(height: 16),
      Container(
        padding: const EdgeInsets.all(17),
        decoration: BoxDecoration(
          color: mint,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 4,
          children: [
            Text('Leave ${tripTime(request.departure)}'),
            if (normal != null)
              Text(
                'Arrive ${tripTime(normal!.arrival)}',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            Text('Arrive by ${tripTime(request.deadline)}'),
            if (problem != null) Text(problem!),
          ],
        ),
      ),
      const SizedBox(height: 18),
      FilledButton.icon(
        onPressed: _openWorkflow,
        icon: Icon(standard ? Icons.search : Icons.restaurant_outlined),
        label: Text(standard ? 'Restaurant search' : 'Eat Mode'),
      ),
      const SizedBox(height: 8),
      if (normal != null)
        OutlinedButton(
          onPressed: () {
            widget.trial?.recordFirstAction('Open Normal route');
            setState(() {
              started = normal;
              selected = null;
              afterLunch = false;
              stage = _Stage.confirmation;
            });
          },
          child: const Text('View Normal route'),
        ),
      if (!inStudy) ...[
        const SizedBox(height: 12),
        TextButton.icon(
          onPressed: _openLiveTrip,
          icon: const Icon(Icons.edit_location_alt_outlined),
          label: Text(isLive ? 'Edit live trip' : 'Plan a live trip'),
        ),
        if (isLive)
          TextButton(
            onPressed: _useStudyScenario,
            child: const Text('Open study scenario'),
          ),
        TextButton(onPressed: _openStudy, child: const Text('Research tools')),
      ],
    ],
  );

  Widget _shortlist() {
    if (loading || problem != null || selected == null) {
      return _InfoPage(
        title: standard ? 'Restaurant search' : 'Eat Mode',
        onBack: _back,
        children: [
          _ModeLine(isLive: isLive),
          const SizedBox(height: 16),
          if (loading) ...[
            const LinearProgressIndicator(),
            const SizedBox(height: 16),
            const Text('Finding meal stops…'),
          ] else ...[
            Text(
              problem ?? 'No matching meal stops',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 12),
            Text(filters.summary),
            const SizedBox(height: 16),
            if (problem != null)
              FilledButton(onPressed: _refresh, child: const Text('Try again'))
            else
              FilledButton(
                onPressed: _editFilters,
                child: const Text('Edit filters'),
              ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: _restoreNormal,
              child: const Text('Normal route'),
            ),
          ],
        ],
      );
    }
    if (standard) {
      return _InfoPage(
        title: 'Restaurant search',
        onBack: _back,
        children: [
          _ModeLine(isLive: isLive),
          const SizedBox(height: 14),
          for (final plan in plans)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 6,
                  children: [
                    Text(
                      plan.restaurant!.name,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    Text(
                      '${plan.restaurant!.rating} out of 5 · \$${plan.restaurant!.price} per person',
                    ),
                    OutlinedButton(
                      onPressed: () {
                        selected = plan;
                        _menu();
                      },
                      child: const Text('Menu details'),
                    ),
                    FilledButton(
                      onPressed: () {
                        selected = plan;
                        _show(_Stage.preview);
                      },
                      child: const Text('Transit directions'),
                    ),
                  ],
                ),
              ),
            ),
        ],
      );
    }
    return ShortlistScreen(
      plans: plans,
      selected: selected!,
      filters: filters,
      onSelect: (plan) => setState(() => selected = plan),
      onPreview: () => _show(_Stage.preview),
      onEditFilters: _editFilters,
      onMenu: _menu,
      onCompare: () => _show(_Stage.compare),
      onBack: _back,
    );
  }

  Widget _confirmation() {
    if (disruption != DemoDisruption.none) {
      final closure = disruption == DemoDisruption.restaurantClosure;
      return _InfoPage(
        title: 'Trip alert',
        onBack: _back,
        children: [
          _ModeLine(isLive: isLive),
          const SizedBox(height: 16),
          Text(
            closure ? 'Restaurant closed' : 'Missed connection',
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 10),
          Text(
            closure
                ? '${started!.restaurant!.name} will be closed at meal arrival.'
                : 'The bus connection before lunch was missed.',
          ),
          const SizedBox(height: 10),
          Text(filters.summary),
          const SizedBox(height: 18),
          FilledButton(
            onPressed: () {
              widget.trial?.recordFirstAction('Replan trip');
              if (!standard) widget.trial?.recordEatModeOpened();
              _report(closure);
            },
            child: Text(closure ? 'Find another meal stop' : 'Replan trip'),
          ),
        ],
      );
    }
    return ConfirmationScreen(
      plan: started!,
      inStudy: inStudy,
      afterLunch: afterLunch,
      onAfterLunch: () => setState(() => afterLunch = true),
      onNormal: _restoreNormal,
      onBack: _back,
      onReport: _report,
    );
  }

  @override
  Widget build(BuildContext context) {
    final screen = switch (stage) {
      _Stage.home => _home(),
      _Stage.shortlist => _shortlist(),
      _Stage.menu => MenuScreen(
        restaurant: selected!.restaurant!,
        onBack: _back,
      ),
      _Stage.compare => CompareScreen(
        plans: plans,
        selected: selected!,
        onSelect: (plan) {
          selected = plan;
          _show(_Stage.shortlist);
        },
        onBack: _back,
      ),
      _Stage.preview when standard => _StandardDirections(
        plan: selected!,
        onStart: _start,
        onBack: _back,
      ),
      _Stage.preview => TripPreviewScreen(
        plan: selected!,
        onStart: _start,
        onNormal: _restoreNormal,
        onBack: _back,
      ),
      _Stage.confirmation => _confirmation(),
    };
    return PopScope(
      canPop: stage == _Stage.home,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _back();
      },
      child: screen,
    );
  }
}

class _ModeLine extends StatelessWidget {
  const _ModeLine({required this.isLive});

  final bool isLive;

  @override
  Widget build(BuildContext context) => Text(
    isLive ? 'Live transit · Google Maps' : 'Study scenario · Simulated trip',
    style: Theme.of(context).textTheme.titleMedium?.copyWith(color: teal),
  );
}

class _InfoPage extends StatelessWidget {
  const _InfoPage({required this.title, required this.children, this.onBack});

  final String title;
  final VoidCallback? onBack;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(title),
      automaticallyImplyLeading: false,
      leading: onBack == null ? null : BackButton(onPressed: onBack),
    ),
    body: SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 580),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: children,
          ),
        ),
      ),
    ),
  );
}

class _StandardDirections extends StatelessWidget {
  const _StandardDirections({
    required this.plan,
    required this.onStart,
    required this.onBack,
  });

  final TripPlan plan;
  final VoidCallback onStart;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) => _InfoPage(
    title: 'Transit directions',
    onBack: onBack,
    children: [
      const _ModeLine(isLive: false),
      const SizedBox(height: 14),
      Text(
        plan.restaurant!.name,
        style: Theme.of(context).textTheme.titleLarge,
      ),
      const SizedBox(height: 4),
      Text('Arrive in ${plan.destination} at ${tripTime(plan.arrival)}'),
      const SizedBox(height: 10),
      for (final (index, leg) in plan.legs.indexed) ...[
        if (index == plan.mealStopAfterLeg)
          ListTile(
            leading: const Icon(Icons.restaurant),
            title: Text('Lunch · ${plan.mealMinutes} min'),
          ),
        ListTile(
          leading: Icon(
            leg.isTransit ? Icons.directions_transit : Icons.directions_walk,
          ),
          title: Text('${leg.label} · ${leg.minutes} min'),
          subtitle: leg.boardStop == null
              ? null
              : Text('${tripTime(leg.departure)} · ${leg.boardStop}'),
        ),
      ],
      const SizedBox(height: 12),
      FilledButton(onPressed: onStart, child: const Text('Start')),
    ],
  );
}
