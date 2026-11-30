import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/theme.dart';
import '../../data/seattle/address_search.dart';
import '../../data/seattle/seattle_meal_provider.dart';
import '../../domain/trip.dart';
import 'meal_filters_button.dart';
import 'planner_links.dart';

Future<MealFilters?> editMeals(BuildContext context, MealFilters current) {
  return showModalBottomSheet<MealFilters>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    constraints: const BoxConstraints(maxWidth: 570),
    builder: (context) => _FiltersForm(current),
  );
}

class _FiltersForm extends StatefulWidget {
  const _FiltersForm(this.current);

  final MealFilters current;

  @override
  State<_FiltersForm> createState() => _FiltersFormState();
}

class _FiltersFormState extends State<_FiltersForm> {
  final form = GlobalKey<FormState>();
  late String diet = widget.current.diet;
  late final allergy = TextEditingController(text: widget.current.allergyNote);
  late final price = TextEditingController(text: '${widget.current.maxPrice}');
  late final walk = TextEditingController(text: '${widget.current.maxWalk}');
  late final added = TextEditingController(text: '${widget.current.maxAdded}');
  late final rating = TextEditingController(
    text: widget.current.minRating.toStringAsFixed(1),
  );
  late final meal = TextEditingController(
    text: '${widget.current.mealMinutes}',
  );

  @override
  void dispose() {
    for (final controller in [allergy, price, walk, added, rating, meal]) {
      controller.dispose();
    }
    super.dispose();
  }

  Widget _number(
    TextEditingController controller,
    String label,
    IconData icon,
    String unit,
    int max, {
    int min = 0,
    bool decimal = false,
  }) => TextFormField(
    controller: controller,
    style: Theme.of(context).textTheme.bodyLarge,
    keyboardType: TextInputType.numberWithOptions(decimal: decimal),
    inputFormatters: decimal ? null : [FilteringTextInputFormatter.digitsOnly],
    decoration: _decoration(label, icon, suffix: unit),
    validator: (value) {
      final number = decimal
          ? double.tryParse(value ?? '')
          : int.tryParse(value ?? '');
      if (number == null || !number.isFinite || number < min || number > max) {
        return 'Enter a number from $min to $max';
      }
      return null;
    },
  );

  InputDecoration _decoration(
    String label,
    IconData icon, {
    String? suffix,
    String? help,
  }) => InputDecoration(
    labelText: label,
    prefixIcon: Icon(icon, size: 28, color: teal),
    prefixIconConstraints: const BoxConstraints(minWidth: 58, minHeight: 54),
    suffixText: suffix,
    helperText: help,
    helperMaxLines: 3,
    errorMaxLines: 2,
  );

  void _apply() {
    if (!form.currentState!.validate()) return;
    Navigator.pop(
      context,
      MealFilters(
        diet: diet,
        allergyNote: allergy.text.trim(),
        maxPrice: int.parse(price.text),
        maxWalk: int.parse(walk.text),
        maxAdded: int.parse(added.text),
        minRating: double.parse(rating.text),
        mealMinutes: int.parse(meal.text),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: Form(
      key: form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Eat Mode filters',
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    initialValue: diet,
                    isExpanded: true,
                    style: Theme.of(context).textTheme.bodyLarge,
                    items: const [
                      DropdownMenuItem(
                        value: 'Vegetarian',
                        child: Text('Vegetarian'),
                      ),
                      DropdownMenuItem(
                        value: 'Any diet',
                        child: Text('Any diet'),
                      ),
                    ],
                    onChanged: (option) =>
                        setState(() => diet = option ?? diet),
                    decoration: _decoration(
                      'Food preference',
                      Icons.eco_outlined,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: allergy,
                    style: Theme.of(context).textTheme.bodyLarge,
                    maxLines: 2,
                    minLines: 1,
                    decoration: _decoration(
                      'Allergy note',
                      Icons.health_and_safety_outlined,
                      help: 'Keep a note to confirm with the restaurant.',
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Trip limits',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 12),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      const gap = 12.0;
                      final largeText =
                          MediaQuery.textScalerOf(context).scale(16) > 18;
                      final useColumns =
                          constraints.maxWidth >= 500 && !largeText;
                      final width = useColumns
                          ? (constraints.maxWidth - gap) / 2
                          : constraints.maxWidth;
                      return Wrap(
                        spacing: gap,
                        runSpacing: 14,
                        children: [
                          for (final field in [
                            _number(
                              walk,
                              'Maximum walking',
                              Icons.directions_walk,
                              'min',
                              180,
                            ),
                            _number(
                              added,
                              'Maximum added travel',
                              Icons.route_outlined,
                              'min',
                              300,
                            ),
                            _number(
                              price,
                              'Budget per person',
                              Icons.payments_outlined,
                              'USD',
                              500,
                            ),
                            _number(
                              rating,
                              'Minimum rating',
                              Icons.star_outline,
                              'out of 5',
                              5,
                              decimal: true,
                            ),
                            _number(
                              meal,
                              'Meal break',
                              Icons.timer_outlined,
                              'min',
                              180,
                              min: 5,
                            ),
                          ])
                            SizedBox(width: width, child: field),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
          SafeArea(
            top: false,
            minimum: const EdgeInsets.fromLTRB(20, 4, 20, 16),
            child: FilledButton(
              onPressed: _apply,
              child: const Text('Apply filters'),
            ),
          ),
        ],
      ),
    ),
  );
}

Future<TripRequest?> editLiveTrip(
  BuildContext context,
  TripRequest initial, {
  SeattleMealProvider? seattle,
  bool directionsOnly = false,
}) async {
  final draft = await _editTripDraft(
    context,
    initial,
    seattle: seattle,
    directionsOnly: directionsOnly,
  );
  return draft?.request;
}

Future<({TripRequest request, MealFilters filters})?> editExistingTrip(
  BuildContext context,
  TripRequest initial,
  MealFilters filters, {
  SeattleMealProvider? seattle,
}) async {
  final draft = await _editTripDraft(
    context,
    initial,
    seattle: seattle,
    filters: filters,
  );
  return draft == null
      ? null
      : (request: draft.request, filters: draft.filters!);
}

typedef _TripDraft = ({TripRequest request, MealFilters? filters});

Future<_TripDraft?> _editTripDraft(
  BuildContext context,
  TripRequest initial, {
  SeattleMealProvider? seattle,
  bool directionsOnly = false,
  MealFilters? filters,
}) {
  return Navigator.of(context).push<_TripDraft>(
    MaterialPageRoute(
      builder: (context) =>
          _LiveTripForm(initial, seattle, directionsOnly, filters),
    ),
  );
}

class _LiveTripForm extends StatefulWidget {
  const _LiveTripForm(
    this.initial,
    this.seattle,
    this.directionsOnly,
    this.filters,
  );

  final TripRequest initial;
  final SeattleMealProvider? seattle;
  final bool directionsOnly;
  final MealFilters? filters;

  @override
  State<_LiveTripForm> createState() => _LiveTripFormState();
}

class _TripEndpoint {
  _TripEndpoint(String text, String? id, GeoPoint? point)
    : controller = TextEditingController(text: text),
      selected = id == null || point == null
          ? null
          : SeattleLocation(
              id: id,
              name: text,
              location: point,
              isAddress: false,
            );

  final TextEditingController controller;
  final FocusNode focus = FocusNode();
  final FocusNode focusGroup = FocusNode();
  SeattleLocation? selected;
  Future<List<SeattleLocation>?>? suggestions;
  Timer? debounce;
  String? error;

  void dispose() {
    debounce?.cancel();
    controller.dispose();
    focus.dispose();
    focusGroup.dispose();
  }
}

enum _TripEditSection {
  route('Route', Icons.route_outlined),
  timing('Timing', Icons.schedule),
  meals('Meal options', Icons.restaurant_outlined);

  const _TripEditSection(this.label, this.icon);

  final String label;
  final IconData icon;
}

class _LiveTripFormState extends State<_LiveTripForm>
    with SingleTickerProviderStateMixin {
  final form = GlobalKey<FormState>();
  late final _TripEndpoint origin = _TripEndpoint(
    widget.initial.origin,
    widget.initial.originId,
    widget.initial.originPoint,
  );
  late final _TripEndpoint destination = _TripEndpoint(
    widget.initial.destination,
    widget.initial.destinationId,
    widget.initial.destinationPoint,
  );
  final FocusNode submitFocus = FocusNode();
  late DateTime departure = widget.initial.departure;
  late DateTime deadline = widget.initial.deadline;
  late MealFilters? filters = widget.filters;
  late final TabController? tabs = widget.filters == null
      ? null
      : (TabController(length: _TripEditSection.values.length, vsync: this)
          ..addListener(_updateSection));
  var section = _TripEditSection.route;
  bool invalidTimes = false;
  bool resolving = false;
  int inputRevision = 0;

  @override
  void dispose() {
    tabs?.dispose();
    origin.dispose();
    destination.dispose();
    submitFocus.dispose();
    super.dispose();
  }

  void _updateSection() {
    final next = _TripEditSection.values[tabs!.index];
    if (section != next) setState(() => section = next);
  }

  void _showSection(_TripEditSection value) {
    tabs?.index = value.index;
  }

  void _focusEndpoint(_TripEndpoint field) {
    if (section == _TripEditSection.route) {
      field.focus.requestFocus();
      return;
    }
    _showSection(_TripEditSection.route);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && section == _TripEditSection.route) {
        field.focus.requestFocus();
      }
    });
  }

  void _swapEndpoints() {
    final startingText = origin.controller.value;
    final startingPlace = origin.selected;
    inputRevision++;
    setState(() {
      origin.controller.value = destination.controller.value;
      origin.selected = destination.selected;
      destination.controller.value = startingText;
      destination.selected = startingPlace;
      for (final endpoint in [origin, destination]) {
        endpoint.debounce?.cancel();
        endpoint.suggestions = null;
        endpoint.error = null;
      }
    });
  }

  Future<void> _editMealOptions() async {
    final updated = await editMeals(context, filters!);
    if (updated != null && mounted) setState(() => filters = updated);
  }

  void _search(_TripEndpoint field, String text) {
    final provider = widget.seattle;
    field.debounce?.cancel();
    inputRevision++;
    setState(() {
      resolving = false;
      field.selected = null;
      field.suggestions = null;
      field.error = null;
    });
    final query = text.trim();
    if (provider == null || query.length < 2) return;
    field.debounce = Timer(const Duration(milliseconds: 140), () {
      if (!mounted || field.controller.text.trim() != query) return;
      _suggest(provider, field, query);
    });
  }

  Future<List<SeattleLocation>?> _suggest(
    SeattleMealProvider provider,
    _TripEndpoint field,
    String query,
  ) {
    final future = provider
        .locationSuggestions(query)
        .then<List<SeattleLocation>?>(
          (places) => places,
          onError: (Object _, StackTrace _) => null,
        );
    setState(() {
      field.error = null;
      field.suggestions = future;
    });
    return future;
  }

  void _select(
    _TripEndpoint field,
    SeattleLocation selected, {
    bool dismissKeyboard = true,
  }) {
    field.debounce?.cancel();
    if (dismissKeyboard) inputRevision++;
    setState(() {
      if (dismissKeyboard) resolving = false;
      field.selected = selected;
      field.controller.text = selected.name;
      field.suggestions = null;
      field.error = null;
    });
    if (dismissKeyboard) field.focus.unfocus();
  }

  Future<bool> _resolve(_TripEndpoint field, int revision) async {
    final provider = widget.seattle;
    if (provider == null || field.selected != null) return true;
    field.debounce?.cancel();
    final query = field.controller.text.trim();
    final pending = field.suggestions;
    var options = await (pending ?? _suggest(provider, field, query));
    if (!mounted || revision != inputRevision) return false;
    if (options == null && pending != null) {
      options = await _suggest(provider, field, query);
      if (!mounted || revision != inputRevision) return false;
    }
    if (options?.length == 1) {
      _select(field, options!.single, dismissKeyboard: false);
      return true;
    }
    if (options != null) {
      setState(() {
        field.error = options!.isEmpty
            ? 'Try the street number and name, or add the city.'
            : 'Select the address or place you want.';
      });
    }
    _focusEndpoint(field);
    return false;
  }

  Future<void> _choose(bool isDeadline) async {
    final currentTime = DateTime.now();
    final now = widget.seattle == null
        ? currentTime
        : inSeattleTime(currentTime);
    final current = isDeadline ? deadline : departure;
    final firstDate = DateUtils.dateOnly(now);
    final date = await showDatePicker(
      context: context,
      initialDate: current.isBefore(firstDate) ? firstDate : current,
      firstDate: firstDate,
      lastDate: firstDate.add(const Duration(days: 14)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(current),
    );
    if (time == null || !mounted) return;
    final result = widget.seattle == null
        ? DateTime(date.year, date.month, date.day, time.hour, time.minute)
        : seattleWallTime(
            date.year,
            date.month,
            date.day,
            time.hour,
            time.minute,
          );
    setState(() {
      if (isDeadline) {
        deadline = result;
      } else {
        departure = result;
        if (!deadline.isAfter(departure)) {
          deadline = departure.add(const Duration(hours: 3));
        }
      }
      invalidTimes = false;
    });
  }

  String _when(DateTime date) =>
      '${MaterialLocalizations.of(context).formatMediumDate(date)} · ${tripTime(date)}';

  Future<void> _apply() async {
    if (resolving) return;
    if (!form.currentState!.validate()) {
      _showSection(_TripEditSection.route);
      return;
    }
    if (!widget.directionsOnly &&
        (!deadline.isAfter(departure) ||
            departure.isBefore(
              DateTime.now().subtract(const Duration(minutes: 1)),
            ))) {
      setState(() => invalidTimes = true);
      _showSection(_TripEditSection.timing);
      return;
    }
    final revision = inputRevision;
    setState(() => resolving = true);
    final valid =
        await _resolve(origin, revision) &&
        mounted &&
        revision == inputRevision &&
        await _resolve(destination, revision);
    if (!mounted || revision != inputRevision) return;
    setState(() => resolving = false);
    if (!valid) return;
    final from = origin.selected;
    final to = destination.selected;
    if (from != null && to != null && from.id == to.id) {
      setState(() => destination.error = 'Choose a different destination.');
      _focusEndpoint(destination);
      return;
    }
    Navigator.pop(context, (
      request: TripRequest(
        origin: origin.controller.text.trim(),
        destination: destination.controller.text.trim(),
        departure: departure,
        deadline: deadline,
        originId: from?.id,
        destinationId: to?.id,
        originPoint: from?.location,
        destinationPoint: to?.location,
      ),
      filters: filters,
    ));
  }

  Future<void> _openMaps() async {
    if (!form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    await openExternal(
      context,
      tripDirections(
        origin.controller.text.trim(),
        destination.controller.text.trim(),
      ),
    );
  }

  Future<void> _submitEndpoint(_TripEndpoint field) async {
    if (field == destination) {
      await _apply();
      return;
    }
    if (resolving) return;
    if (field.controller.text.trim().length < 2) {
      destination.focus.requestFocus();
      return;
    }
    final revision = inputRevision;
    final resolved = await _resolve(field, revision);
    if (mounted &&
        resolved &&
        revision == inputRevision &&
        field.focus.hasFocus) {
      destination.focus.requestFocus();
    }
  }

  void _chooseSuggestion(_TripEndpoint field, SeattleLocation option) {
    final keyboardSelection =
        field.focusGroup.hasFocus && !field.focus.hasFocus;
    _select(field, option);
    if (keyboardSelection) {
      (field == origin ? destination.focus : submitFocus).requestFocus();
    }
  }

  Widget _locationField(
    _TripEndpoint field, {
    required String label,
    required String example,
    required IconData icon,
    required TextInputAction action,
  }) {
    return Focus(
      focusNode: field.focusGroup,
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (_) => setState(() {}),
      child: TextFieldTapRegion(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              controller: field.controller,
              focusNode: field.focus,
              autofocus:
                  identical(field, origin) && field.controller.text.isEmpty,
              keyboardType: TextInputType.streetAddress,
              stylusHandwritingEnabled: false,
              autocorrect: false,
              textCapitalization: TextCapitalization.words,
              textInputAction: action,
              decoration: InputDecoration(
                labelText: label,
                hintText: example,
                prefixIcon: Icon(
                  icon,
                  color: field.selected == null ? null : teal,
                ),
                suffixIcon: field.controller.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: identical(field, origin)
                            ? 'Clear starting point'
                            : 'Clear destination',
                        onPressed: () {
                          field.controller.clear();
                          _search(field, '');
                          field.focus.requestFocus();
                        },
                        icon: const Icon(Icons.close),
                      ),
                errorText: field.error,
                errorMaxLines: 3,
              ),
              onChanged: (text) => _search(field, text),
              onEditingComplete: field.controller.clearComposing,
              onFieldSubmitted: (_) => _submitEndpoint(field),
              validator: (value) => (value?.trim().length ?? 0) < 2
                  ? 'Enter an address or place.'
                  : null,
            ),
            if (field.suggestions case final suggestions?
                when field.focusGroup.hasFocus)
              FutureBuilder<List<SeattleLocation>?>(
                future: suggestions,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: LinearProgressIndicator(),
                    );
                  }
                  final options = snapshot.data;
                  if (options == null) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(
                          padding: EdgeInsets.only(top: 8),
                          child: Text('Place search is unavailable.'),
                        ),
                        TextButton.icon(
                          onPressed: () {
                            field.focus.requestFocus();
                            _search(field, field.controller.text);
                          },
                          icon: const Icon(Icons.refresh),
                          label: const Text('Retry place search'),
                        ),
                      ],
                    );
                  }
                  if (options.isEmpty) {
                    return const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: Text(
                        'No Seattle-area match. Try a street address or open the trip in Google Maps.',
                      ),
                    );
                  }
                  return Column(
                    children: [
                      for (final option in options.take(5))
                        ListTile(
                          leading: Icon(
                            option.isTransitStop
                                ? Icons.directions_transit
                                : Icons.location_on_outlined,
                          ),
                          title: Text(option.name),
                          subtitle: option.secondaryText == null
                              ? null
                              : Text(option.secondaryText!),
                          onTap: () => _chooseSuggestion(field, option),
                        ),
                    ],
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _routeFields() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 14,
    children: [
      if (tabs != null)
        Align(
          alignment: Alignment.centerRight,
          child: OutlinedButton.icon(
            onPressed: resolving ? null : _swapEndpoints,
            icon: const Icon(Icons.swap_vert, size: 24),
            label: const Text('Swap start and destination'),
          ),
        ),
      _locationField(
        origin,
        label: 'Starting address or place',
        example: 'e.g. UW Stadium or 400 Broad St',
        icon: Icons.trip_origin,
        action: TextInputAction.next,
      ),
      _locationField(
        destination,
        label: 'Destination address or place',
        example: 'e.g. UW Mechanical Building',
        icon: Icons.flag_outlined,
        action: TextInputAction.done,
      ),
    ],
  );

  Widget _timingFields() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: tabs == null ? 0 : 8,
    children: [
      if (widget.seattle != null) const Text('All times are Pacific Time.'),
      if (widget.directionsOnly)
        const Text('Google Maps calculates directions when it opens.')
      else ...[
        Card(
          color: mint,
          child: ListTile(
            leading: const Icon(Icons.schedule, size: 26),
            title: const Text('Leave'),
            subtitle: Text(_when(departure)),
            trailing: tabs == null
                ? null
                : const Icon(Icons.edit_calendar_outlined),
            onTap: resolving ? null : () => _choose(false),
          ),
        ),
        Card(
          color: mint,
          child: ListTile(
            leading: const Icon(Icons.flag_outlined, size: 26),
            title: const Text('Arrive by'),
            subtitle: Text(_when(deadline)),
            trailing: tabs == null
                ? null
                : const Icon(Icons.edit_calendar_outlined),
            onTap: resolving ? null : () => _choose(true),
          ),
        ),
        if (invalidTimes)
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text('Choose a future departure and a later arrival limit.'),
          ),
      ],
    ],
  );

  Widget _mealFields(MealFilters current) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 8,
    children: [
      Card(
        color: mint,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 6,
            children: [
              Text(
                current.summary,
                style: Theme.of(context).textTheme.bodyLarge,
              ),
              Text(
                '${current.mealMinutes} min meal · ${current.maxAdded} min maximum detour',
              ),
              Text('${current.minRating.toStringAsFixed(1)}+ minimum rating'),
              if (current.allergyNote.isNotEmpty)
                const Text('Allergy note included'),
            ],
          ),
        ),
      ),
      Align(
        alignment: Alignment.centerRight,
        child: MealFiltersButton(
          onPressed: _editMealOptions,
          label: 'Edit meal filters',
        ),
      ),
    ],
  );

  Widget _sectionTabs(TabController controller) {
    final labelSize = MediaQuery.textScalerOf(context).scale(17);
    return TabBar(
      controller: controller,
      labelPadding: const EdgeInsets.symmetric(horizontal: 4),
      indicatorSize: TabBarIndicatorSize.tab,
      dividerColor: Colors.transparent,
      labelColor: teal,
      unselectedLabelColor: ink,
      labelStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
      indicator: BoxDecoration(
        color: mint,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: teal, width: 2),
      ),
      tabs: [
        for (final item in _TripEditSection.values)
          Tab(
            height: 42 + labelSize * 2.4,
            iconMargin: const EdgeInsets.only(bottom: 2),
            icon: Icon(item.icon, size: 26),
            child: Text(item.label, textAlign: TextAlign.center, maxLines: 2),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        tabs != null
            ? 'Edit trip'
            : widget.seattle == null
            ? 'Google Maps trip'
            : 'Seattle trip',
      ),
    ),
    body: SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 580),
          child: Form(
            key: form,
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (tabs case final controller?)
                    _sectionTabs(controller)
                  else
                    Text(
                      'Plan a transit trip',
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                  const SizedBox(height: 18),
                  Visibility(
                    visible: section == _TripEditSection.route,
                    maintainState: true,
                    child: _routeFields(),
                  ),
                  if (tabs == null) const SizedBox(height: 14),
                  if (tabs == null || section == _TripEditSection.timing)
                    _timingFields(),
                  if (section == _TripEditSection.meals) _mealFields(filters!),
                  const SizedBox(height: 18),
                  FilledButton(
                    focusNode: submitFocus,
                    onPressed: resolving ? null : _apply,
                    child: Text(
                      resolving
                          ? 'Finding places…'
                          : widget.directionsOnly
                          ? 'Open Google Maps'
                          : tabs != null
                          ? 'Save trip'
                          : 'Use this trip',
                    ),
                  ),
                  if (widget.seattle != null &&
                      section == _TripEditSection.route) ...[
                    TextButton.icon(
                      onPressed: _openMaps,
                      icon: const Icon(Icons.map_outlined),
                      label: const Text('Open this trip in Google Maps'),
                    ),
                    const Padding(
                      padding: EdgeInsets.only(top: 12),
                      child: Text(
                        'Address data provided by permission of King County.',
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
