import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/theme.dart';
import '../../data/seattle/scheduled_network.dart';
import '../../data/seattle/seattle_meal_provider.dart';
import '../../domain/trip.dart';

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

class _LiveTripFormState extends State<_LiveTripForm> {
  final form = GlobalKey<FormState>();
  late final origin = TextEditingController(text: widget.initial.origin);
  late final destination = TextEditingController(
    text: widget.initial.destination,
  );
  late DateTime departure = widget.initial.departure;
  late DateTime deadline = widget.initial.deadline;
  bool invalidTimes = false;
  bool invalidStops = false;
  late String? originId = widget.initial.originId;
  late String? destinationId = widget.initial.destinationId;

  Future<void> _pickStop({required bool start}) async {
    final selected = await Navigator.of(context).push<SeattleStop>(
      MaterialPageRoute(
        builder: (context) => _StopPicker(
          widget.seattle!,
          start ? 'Starting stop' : 'Destination stop',
        ),
      ),
    );
    if (!mounted || selected == null) return;
    setState(() {
      invalidStops = false;
      if (start) {
        origin.text = selected.name;
        originId = selected.id;
      } else {
        destination.text = selected.name;
        destinationId = selected.id;
      }
    });
  }

  @override
  void dispose() {
    origin.dispose();
    destination.dispose();
    super.dispose();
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

  void _apply() {
    if (!form.currentState!.validate()) return;
    if (widget.seattle != null &&
        (originId == null ||
            destinationId == null ||
            originId == destinationId)) {
      setState(() => invalidStops = true);
      return;
    }
    if (!widget.directionsOnly &&
        (!deadline.isAfter(departure) ||
            departure.isBefore(
              DateTime.now().subtract(const Duration(minutes: 1)),
            ))) {
      setState(() => invalidTimes = true);
      return;
    }
    Navigator.pop(
      context,
      TripRequest(
        origin: origin.text.trim(),
        destination: destination.text.trim(),
        departure: departure,
        deadline: deadline,
        originId: originId,
        destinationId: destinationId,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.seattle == null ? 'Google Maps trip' : 'Seattle trip'),
    ),
    body: SafeArea(
      child: Form(
        key: form,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              'Plan a transit trip',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 18),
            if (widget.seattle != null) ...[
              OutlinedButton.icon(
                onPressed: () => _pickStop(start: true),
                icon: const Icon(Icons.trip_origin),
                label: Text(
                  origin.text.isEmpty ? 'Choose starting stop' : origin.text,
                ),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () => _pickStop(start: false),
                icon: const Icon(Icons.flag_outlined),
                label: Text(
                  destination.text.isEmpty
                      ? 'Choose destination stop'
                      : destination.text,
                ),
              ),
              if (invalidStops)
                const Text('Choose two different Seattle-area stops.'),
              const SizedBox(height: 14),
              const Text('All times are Pacific Time.'),
            ] else
              for (final (controller, label) in [
                (origin, 'Starting point'),
                (destination, 'Destination'),
              ]) ...[
                TextFormField(
                  controller: controller,
                  decoration: InputDecoration(labelText: label),
                  textInputAction: TextInputAction.next,
                  validator: (value) => (value?.trim().length ?? 0) < 3
                      ? 'Enter a place or address'
                      : null,
                ),
                const SizedBox(height: 14),
              ],
            if (widget.directionsOnly)
              const Text('Google Maps calculates directions when it opens.')
            else ...[
              Card(
                color: mint,
                child: ListTile(
                  leading: const Icon(Icons.schedule),
                  title: const Text('Leave'),
                  subtitle: Text(_when(departure)),
                  onTap: () => _choose(false),
                ),
              ),
              Card(
                color: mint,
                child: ListTile(
                  leading: const Icon(Icons.flag_outlined),
                  title: const Text('Arrive by'),
                  subtitle: Text(_when(deadline)),
                  onTap: () => _choose(true),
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
              onPressed: _apply,
              child: Text(
                widget.directionsOnly ? 'Open Google Maps' : 'Use this trip',
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _StopPicker extends StatefulWidget {
  const _StopPicker(this.provider, this.title);
  final SeattleMealProvider provider;
  final String title;

  @override
  State<_StopPicker> createState() => _StopPickerState();
}

class _StopPickerState extends State<_StopPicker> {
  final _query = TextEditingController();
  Future<List<SeattleStop>>? _suggestions;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _lookup(String typed) => setState(() {
    _suggestions = typed.trim().length < 2
        ? null
        : widget.provider.stopSuggestions(typed.trim());
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.title)),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          TextField(
            controller: _query,
            textInputAction: TextInputAction.search,
            onChanged: _lookup,
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              labelText: 'Search stops',
            ),
          ),
          const SizedBox(height: 8),
          if (_suggestions == null)
            Wrap(
              spacing: 6,
              children: [
                for (final name in [
                  'Westlake',
                  'University District',
                  'Capitol Hill',
                  'SeaTac',
                ])
                  ActionChip(
                    label: Text(name),
                    onPressed: () {
                      _query.text = name;
                      _lookup(name);
                    },
                  ),
              ],
            )
          else
            FutureBuilder<List<SeattleStop>>(
              future: _suggestions,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const LinearProgressIndicator();
                }
                if (snapshot.hasError) {
                  return const Text(
                    'Could not load the transit stops. Try searching again.',
                  );
                }
                final stops = snapshot.data ?? const [];
                if (stops.isEmpty) {
                  return const Text('No stops found. Try a shorter name.');
                }
                return Column(
                  children: [
                    for (final stop in stops)
                      ListTile(
                        leading: const Icon(Icons.directions_transit),
                        title: Text(stop.name),
                        onTap: () => Navigator.pop(context, stop),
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
