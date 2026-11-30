import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/theme.dart';
import '../../data/seattle/address_search.dart';
import '../../data/seattle/seattle_meal_provider.dart';
import '../../domain/trip.dart';
import 'planner_links.dart';

Future<MealFilters?> editMeals(BuildContext context, MealFilters current) {
  return showModalBottomSheet<MealFilters>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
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
    for (final controller in [price, walk, added, rating, meal]) {
      controller.dispose();
    }
    super.dispose();
  }

  Widget _number(
    TextEditingController controller,
    String label,
    String unit,
    int max, {
    int min = 0,
    bool decimal = false,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: TextFormField(
      controller: controller,
      style: Theme.of(context).textTheme.bodyLarge,
      keyboardType: TextInputType.numberWithOptions(decimal: decimal),
      inputFormatters: decimal
          ? null
          : [FilteringTextInputFormatter.digitsOnly],
      decoration: InputDecoration(labelText: label, suffixText: unit),
      validator: (value) {
        final number = decimal
            ? double.tryParse(value ?? '')
            : int.tryParse(value ?? '');
        if (number == null ||
            !number.isFinite ||
            number < min ||
            number > max) {
          return 'Enter a number from $min to $max';
        }
        return null;
      },
    ),
  );

  void _apply() {
    if (!form.currentState!.validate()) return;
    Navigator.pop(
      context,
      MealFilters(
        diet: diet,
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
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
        children: [
          Text(
            'Meal filters',
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 18),
          DropdownButtonFormField<String>(
            initialValue: diet,
            items: ['Vegetarian', 'Any diet']
                .map(
                  (option) =>
                      DropdownMenuItem(value: option, child: Text(option)),
                )
                .toList(),
            onChanged: (option) => setState(() => diet = option ?? diet),
            decoration: const InputDecoration(labelText: 'Diet'),
          ),
          const SizedBox(height: 14),
          _number(price, 'Budget per person', 'USD', 500),
          _number(walk, 'Maximum walking', 'min', 180),
          _number(added, 'Maximum added travel', 'min', 300),
          _number(rating, 'Minimum rating', 'out of 5', 5, decimal: true),
          _number(meal, 'Time for lunch', 'min', 180, min: 5),
          FilledButton(onPressed: _apply, child: const Text('Apply filters')),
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
}) {
  return Navigator.of(context).push<TripRequest>(
    MaterialPageRoute(
      builder: (context) => _LiveTripForm(initial, seattle, directionsOnly),
    ),
  );
}

class _LiveTripForm extends StatefulWidget {
  const _LiveTripForm(this.initial, this.seattle, this.directionsOnly);

  final TripRequest initial;
  final SeattleMealProvider? seattle;
  final bool directionsOnly;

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

class _LiveTripFormState extends State<_LiveTripForm> {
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
  bool invalidTimes = false;
  bool resolving = false;
  int inputRevision = 0;

  @override
  void dispose() {
    origin.dispose();
    destination.dispose();
    submitFocus.dispose();
    super.dispose();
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
    field.focus.requestFocus();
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
    if (resolving || !form.currentState!.validate()) return;
    if (!widget.directionsOnly &&
        (!deadline.isAfter(departure) ||
            departure.isBefore(
              DateTime.now().subtract(const Duration(minutes: 1)),
            ))) {
      setState(() => invalidTimes = true);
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
      return;
    }
    Navigator.pop(
      context,
      TripRequest(
        origin: origin.controller.text.trim(),
        destination: destination.controller.text.trim(),
        departure: departure,
        deadline: deadline,
        originId: from?.id,
        destinationId: to?.id,
        originPoint: from?.location,
        destinationPoint: to?.location,
      ),
    );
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

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.seattle == null ? 'Google Maps trip' : 'Seattle trip'),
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
                  Text(
                    'Plan a transit trip',
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 18),
                  _locationField(
                    origin,
                    label: 'Starting address or place',
                    example: 'e.g. UW Stadium or 400 Broad St',
                    icon: Icons.trip_origin,
                    action: TextInputAction.next,
                  ),
                  const SizedBox(height: 14),
                  _locationField(
                    destination,
                    label: 'Destination address or place',
                    example: 'e.g. UW Mechanical Building',
                    icon: Icons.flag_outlined,
                    action: TextInputAction.done,
                  ),
                  const SizedBox(height: 14),
                  if (widget.seattle != null)
                    const Text('All times are Pacific Time.'),
                  if (widget.directionsOnly)
                    const Text(
                      'Google Maps calculates directions when it opens.',
                    )
                  else ...[
                    Card(
                      color: mint,
                      child: ListTile(
                        leading: const Icon(Icons.schedule),
                        title: const Text('Leave'),
                        subtitle: Text(_when(departure)),
                        onTap: resolving ? null : () => _choose(false),
                      ),
                    ),
                    Card(
                      color: mint,
                      child: ListTile(
                        leading: const Icon(Icons.flag_outlined),
                        title: const Text('Arrive by'),
                        subtitle: Text(_when(deadline)),
                        onTap: resolving ? null : () => _choose(true),
                      ),
                    ),
                    if (invalidTimes)
                      const Padding(
                        padding: EdgeInsets.all(12),
                        child: Text(
                          'Choose a future departure and a later arrival limit.',
                        ),
                      ),
                  ],
                  const SizedBox(height: 18),
                  FilledButton(
                    focusNode: submitFocus,
                    onPressed: resolving ? null : _apply,
                    child: Text(
                      resolving
                          ? 'Finding places…'
                          : widget.directionsOnly
                          ? 'Open Google Maps'
                          : 'Use this trip',
                    ),
                  ),
                  if (widget.seattle != null) ...[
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
