import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../data/demo_route_provider.dart';
import '../../data/live/live_route_provider.dart';
import '../../data/live/place_photo_provider.dart';
import '../../data/seattle/seattle_meal_provider.dart';
import '../../domain/trip.dart';
import '../study/study_screen.dart';
import 'google_dish_photo.dart';
import 'meal_filters_button.dart';
import 'planner_forms.dart';
import 'planner_links.dart';
import 'planner_screens.dart';
import 'trip_details.dart';

enum _Stage { home, shortlist, menu, compare, preview, confirmation }

class PlannerFlow extends StatefulWidget {
  const PlannerFlow({
    super.key,
    this.trial,
    this.initialRequest,
    this.initialProvider,
  });

  final StudyTrial? trial;
  final TripRequest? initialRequest;
  final RouteProvider? initialProvider;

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
  late TripRequest request = widget.initialRequest ?? demoTrip;
  TripPlan? normal;
  TripPlan? selected;
  TripPlan? started;
  List<TripPlan> plans = const [];
  DemoDisruption disruption = DemoDisruption.none;
  String? closedId;
  String? missedId;
  String? problem;
  bool afterLunch = false;
  final closedStops = <String>{};
  final dishPhotos = <String, DishPhotoSelection>{};
  bool get isReal => widget.initialProvider != null;
  SeattleMealProvider? get seattle => switch (widget.initialProvider) {
    final SeattleMealProvider provider => provider,
    _ => null,
  };
  TripSource get source => switch (widget.initialProvider) {
    SeattleMealProvider() => TripSource.seattle,
    LiveRouteProvider() => TripSource.google,
    _ => TripSource.study,
  };
  bool loadingNormal = true;
  String? normalProblem;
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
        Navigator.of(context).maybePop();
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
    final activeRequest = request;
    try {
      final route = await (widget.initialProvider ?? demo).normal(
        activeRequest,
      );
      if (mounted && identical(activeRequest, request)) {
        setState(() {
          normal = route;
          loadingNormal = false;
          normalProblem = route == null
              ? 'No route fits this arrival time.'
              : null;
        });
      }
    } on Exception catch (error) {
      if (mounted && identical(activeRequest, request)) {
        setState(() {
          loadingNormal = false;
          normalProblem = _problem(error);
        });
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
      final matches = await _search();
      if (!mounted || version != requestVersion) return;
      setState(() {
        plans = matches;
        selected =
            matches.where((plan) => plan.id == lastId).firstOrNull ??
            matches.where((plan) => plan.id == 'xian').firstOrNull ??
            matches.firstOrNull;
        loading = false;
      });
    } on Exception catch (error) {
      if (!mounted || version != requestVersion) return;
      setState(() {
        plans = const [];
        selected = null;
        loading = false;
        problem = _problem(error);
      });
    }
  }

  Future<void> _editFilters({MealFilterField? field}) async {
    final next = await editMeals(context, filters, field: field);
    if (next == null || !mounted) return;
    setState(() => filters = next);
    if (stage != _Stage.home) await _refresh();
  }

  Future<void> _editTrip() async {
    final next = await editExistingTrip(
      context,
      request,
      filters,
      seattle: seattle,
    );
    if (next == null || !mounted) return;
    final updated = next.request;
    if (request.origin == updated.origin &&
        request.destination == updated.destination &&
        request.originId == updated.originId &&
        request.destinationId == updated.destinationId &&
        request.departure == updated.departure &&
        request.deadline == updated.deadline) {
      setState(() => filters = next.filters);
      return;
    }
    ++requestVersion;
    setState(() {
      request = updated;
      filters = next.filters;
      normalProblem = null;
      loadingNormal = true;
      normal = null;
      plans = const [];
      selected = null;
      started = null;
      closedStops.clear();
      dishPhotos.clear();
      disruption = DemoDisruption.none;
    });
    await _loadNormal();
  }

  Future<List<TripPlan>> _search() async => switch (widget.initialProvider) {
    final SeattleMealProvider provider => provider.replan(
      request,
      filters,
      excludedPlanIds: closedStops,
    ),
    final LiveRouteProvider provider => provider.replan(
      request,
      filters,
      excludedPlanIds: closedStops,
    ),
    final RouteProvider provider => provider.search(request, filters),
    null when standard => demo.allPlans(
      request,
      filters,
      closedId: closedId,
      missedId: missedId,
    ),
    null => demo.eligiblePlans(
      request,
      filters,
      closedId: closedId,
      missedId: missedId,
    ),
  };

  String _problem(Exception error) => switch (error) {
    SeattlePlanningException(:final message) ||
    LiveRouteException(:final message) => message,
    _ => 'Could not find a route. Try again or check Google Maps.',
  };

  void _menu() {
    menuParent = stage;
    _show(_Stage.menu);
  }

  bool _canChooseDishPhoto(Restaurant restaurant) =>
      PlacePhotoProvider.isConfigured &&
      PlacePhotoProvider.supports(restaurant);

  Future<void> _restaurantPhotos(TripPlan plan) async {
    final restaurant = plan.restaurant;
    if (restaurant == null) return;
    if (!_canChooseDishPhoto(restaurant)) {
      if (restaurantMapsListing(restaurant) case final link?) {
        await openExternal(context, link);
      }
      return;
    }
    final chosen = await Navigator.of(context).push<DishPhotoSelection>(
      MaterialPageRoute(
        builder: (_) => GoogleDishPhotoPicker(
          restaurant: restaurant,
          provider: PlacePhotoProvider(),
        ),
      ),
    );
    if (mounted && chosen != null) {
      setState(() => dishPhotos[plan.id] = chosen);
    }
  }

  Future<void> _start() async {
    final plan = selected;
    if (plan == null) return;
    if (!standard && !plan.fitsDeadline) return;
    if (!plan.isStudy && !plan.restaurant!.menuVerified) {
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
    if (isReal) {
      final start = DateTime.now().add(const Duration(minutes: 2));
      final now = seattle == null ? start : inSeattleTime(start);
      if (!request.deadline.isAfter(now)) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Edit the trip to choose a later arrival limit.'),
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
          originId: request.originId,
          destinationId: request.destinationId,
          originPoint: request.originPoint,
          destinationPoint: request.destinationPoint,
        ),
        seattle: seattle,
      );
      if (next == null || !mounted) return;
      request = next;
      normal = null;
      loadingNormal = true;
      normalProblem = null;
      _loadNormal();
    }
    setState(() {
      shortlistParent = _Stage.confirmation;
      disruption = closure
          ? DemoDisruption.restaurantClosure
          : DemoDisruption.missedConnection;
      if (closure) {
        closedId = plan.id;
        closedStops.add(plan.id);
      } else {
        missedId = plan.id;
      }
    });
    await _refresh();
  }

  Widget _home() => _InfoPage(
    title: 'Normal route',
    onBack: _back,
    children: [
      _ModeLine(source: source),
      if (isReal) ...[
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: _editTrip,
              icon: const Icon(Icons.edit_location_alt_outlined, size: 26),
              label: const Text('Edit trip'),
            ),
            MealFiltersButton(onPressed: _editFilters),
          ],
        ),
      ],
      const SizedBox(height: 14),
      if (normal case final plan? when isReal)
        tripRouteMap(plan)
      else ...[
        Text(request.origin, style: Theme.of(context).textTheme.headlineMedium),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 3),
          child: Icon(Icons.south, color: teal),
        ),
        Text(
          request.destination,
          style: Theme.of(context).textTheme.headlineMedium,
        ),
      ],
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
            Text(
              'Leave ${tripTime(request.departure)}',
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            if (normal != null)
              Text(
                'Arrive ${tripTime(normal!.arrival)}',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
            Text(
              'Arrive by ${tripTime(request.deadline)}',
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            if (loadingNormal) const LinearProgressIndicator(),
            if (normalProblem != null) Text(normalProblem!),
          ],
        ),
      ),
      const SizedBox(height: 18),
      FilledButton.icon(
        onPressed: loadingNormal ? null : _openWorkflow,
        icon: Icon(standard ? Icons.search : Icons.restaurant_outlined),
        label: Text(
          standard
              ? 'Restaurant search'
              : isReal
              ? 'Find meal stops'
              : 'Eat Mode',
        ),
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
      if (isReal) ...[
        const SizedBox(height: 12),
        if (normalProblem != null)
          OutlinedButton.icon(
            onPressed: () => openExternal(
              context,
              tripDirections(request.origin, request.destination),
            ),
            icon: const Icon(Icons.map_outlined),
            label: const Text('Check the route in Google Maps'),
          ),
        if (source == TripSource.seattle) const Text(metroNotice),
      ],
    ],
  );

  Widget _shortlist() {
    if (loading || problem != null || selected == null) {
      return _InfoPage(
        title: standard ? 'Restaurant search' : 'Eat Mode',
        onBack: _back,
        children: [
          _ModeLine(source: source),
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
              MealFiltersButton(onPressed: _editFilters, label: 'Edit filters'),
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
          _ModeLine(source: source),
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
      onEditCriterion: (field) => _editFilters(field: field),
      onMenu: _menu,
      onCompare: () => _show(_Stage.compare),
      onBack: _back,
      dishPhotos: dishPhotos,
      onPhotos: selected!.isStudy ? null : _restaurantPhotos,
    );
  }

  Widget _confirmation() {
    if (disruption != DemoDisruption.none) {
      final closure = disruption == DemoDisruption.restaurantClosure;
      return _InfoPage(
        title: 'Trip alert',
        onBack: _back,
        children: [
          _ModeLine(source: source),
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
        allergyNote: filters.allergyNote,
        dishPhoto: dishPhotos[selected!.id],
        onDishPhoto:
            selected!.isStudy || !_canChooseDishPhoto(selected!.restaurant!)
            ? null
            : () => _restaurantPhotos(selected!),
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
        allergyNote: filters.allergyNote,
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
  const _ModeLine({required this.source});

  final TripSource source;

  @override
  Widget build(BuildContext context) => Text(switch (source) {
    TripSource.seattle => 'Seattle schedules · Pacific Time',
    TripSource.google => 'Transit estimates · Google Maps',
    TripSource.study => 'Study scenario · Simulated trip',
  }, style: Theme.of(context).textTheme.titleMedium?.copyWith(color: teal));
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
      const _ModeLine(source: TripSource.study),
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
