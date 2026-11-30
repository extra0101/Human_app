import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/theme.dart';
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

Future<TripRequest?> editLiveTrip(BuildContext context, TripRequest initial) {
  return Navigator.of(context).push<TripRequest>(
    MaterialPageRoute(builder: (context) => _LiveTripForm(initial)),
  );
}

class _LiveTripForm extends StatefulWidget {
  const _LiveTripForm(this.initial);

  final TripRequest initial;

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

  @override
  void dispose() {
    origin.dispose();
    destination.dispose();
    super.dispose();
  }

  Future<void> _choose(bool isDeadline) async {
    final now = DateTime.now();
    final current = isDeadline ? deadline : departure;
    final firstDate = DateUtils.dateOnly(now);
    final date = await showDatePicker(
      context: context,
      initialDate: current.isBefore(firstDate) ? firstDate : current,
      firstDate: firstDate,
      lastDate: firstDate.add(const Duration(days: 7)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(current),
    );
    if (time == null || !mounted) return;
    final result = DateTime(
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
    if (!deadline.isAfter(departure) ||
        departure.isBefore(
          DateTime.now().subtract(const Duration(minutes: 1)),
        )) {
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
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Live trip')),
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
            const SizedBox(height: 18),
            FilledButton(onPressed: _apply, child: const Text('Use this trip')),
          ],
        ),
      ),
    ),
  );
}
