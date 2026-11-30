import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../domain/trip.dart';
import 'google_dish_photo.dart';
import 'planner_links.dart';
import 'planner_screens.dart';

class MenuScreen extends StatelessWidget {
  const MenuScreen({
    super.key,
    required this.restaurant,
    required this.onBack,
    this.dishPhoto,
    this.onDishPhoto,
    this.allergyNote = '',
  });

  final Restaurant restaurant;
  final VoidCallback onBack;
  final DishPhotoSelection? dishPhoto;
  final VoidCallback? onDishPhoto;
  final String allergyNote;

  @override
  Widget build(BuildContext context) {
    final menu = webLink(restaurant.menuUrl);
    final maps = restaurantMapsListing(restaurant);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Menu details'),
        leading: BackButton(onPressed: onBack),
      ),
      body: _PageBody(
        children: [
          Text(
            restaurant.name,
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          if (allergyNote.isNotEmpty) AllergyReminder(note: allergyNote),
          const SizedBox(height: 16),
          if (restaurant.hasPhoto || dishPhoto != null) ...[
            AspectRatio(
              aspectRatio: 1.7,
              child: RestaurantPhoto(
                restaurant: restaurant,
                dishPhoto: dishPhoto,
              ),
            ),
            if (dishPhoto case final chosen?)
              GoogleDishPhotoCredits(attributions: chosen.attributions)
            else
              RestaurantPhotoCredit(restaurant: restaurant),
            const SizedBox(height: 16),
          ],
          if (onDishPhoto != null) ...[
            OutlinedButton.icon(
              onPressed: onDishPhoto,
              icon: const Icon(Icons.photo_library_outlined),
              label: Text(
                dishPhoto == null ? 'Choose dish photo' : 'Change dish photo',
              ),
            ),
            const SizedBox(height: 12),
          ],
          _Panel(
            children: [
              Text(
                restaurant.dish,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              Text(restaurant.description),
              if (restaurant.price != null)
                Text('\$${restaurant.price} per person'),
              if (restaurant.rating != null)
                Text('${restaurant.rating!.toStringAsFixed(1)} out of 5'),
            ],
          ),
          const SizedBox(height: 12),
          _Panel(
            color: mint,
            children: [
              Text(
                restaurant.menuVerified
                    ? 'Menu evidence'
                    : 'Confirm with the restaurant',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              if (restaurant.evidence.isNotEmpty) Text(restaurant.evidence),
              if (restaurant.menuVerified)
                const Text(
                  'Ask about ingredients or preparation if you have an allergy.',
                ),
            ],
          ),
          if (menu != null) ...[
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: () => openExternal(context, menu),
              icon: const Icon(Icons.open_in_new),
              label: const Text('Restaurant website'),
            ),
          ],
          if (maps != null) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => openExternal(context, maps),
              icon: const Icon(Icons.map_outlined),
              label: const Text('View place in Google Maps'),
            ),
          ],
          for (final credit in restaurant.attributions.entries)
            if (webLink(credit.value) case final url?)
              TextButton(
                onPressed: () => openExternal(context, url),
                child: Text(credit.key),
              )
            else
              Text(credit.key),
        ],
      ),
    );
  }
}

class CompareScreen extends StatelessWidget {
  const CompareScreen({
    super.key,
    required this.plans,
    required this.selected,
    required this.onSelect,
    required this.onBack,
  });

  final List<TripPlan> plans;
  final TripPlan selected;
  final ValueChanged<TripPlan> onSelect;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Compare meal stops'),
      leading: BackButton(onPressed: onBack),
    ),
    body: _PageBody(
      children: [
        for (final plan in plans) ...[
          _Panel(
            color: plan.id == selected.id ? mint : Colors.white,
            children: [
              Text(
                plan.restaurant!.name,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              Text(plan.restaurant!.dish),
              Text('Arrive ${tripTime(plan.arrival)}'),
              Text('${plan.walkMinutes} min walk · ${plan.addedTravelLabel}'),
              if (plan.restaurant!.price != null)
                Text('\$${plan.restaurant!.price} per person'),
              if (!plan.isStudy && !plan.restaurant!.menuVerified)
                const Text('Check the menu and meal price'),
              const SizedBox(height: 6),
              OutlinedButton(
                onPressed: () => onSelect(plan),
                child: Text(
                  plan.id == selected.id
                      ? 'Keep this stop'
                      : 'Choose this stop',
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
        ],
      ],
    ),
  );
}

class ConfirmationScreen extends StatelessWidget {
  const ConfirmationScreen({
    super.key,
    required this.plan,
    required this.inStudy,
    required this.afterLunch,
    required this.onAfterLunch,
    required this.onNormal,
    required this.onBack,
    required this.onReport,
  });

  final TripPlan plan;
  final bool inStudy;
  final bool afterLunch;
  final VoidCallback onAfterLunch;
  final VoidCallback onNormal;
  final VoidCallback onBack;
  final ValueChanged<bool> onReport;

  @override
  Widget build(BuildContext context) {
    final mealSplit = plan.mealStopAfterLeg;
    final activeLegs = mealSplit == null
        ? plan.legs
        : afterLunch
        ? plan.legs.skip(mealSplit)
        : plan.legs.take(mealSplit);
    final next = activeLegs.where((leg) => leg.isTransit).firstOrNull;
    final after = plan.nextAfterMeal;
    final restaurant = plan.restaurant;
    final arrival = plan.mealArrival;
    final onFoot = next == null;
    return Scaffold(
      appBar: AppBar(
        title: Text(afterLunch ? 'Continue the trip' : 'Trip started'),
        leading: BackButton(onPressed: onBack),
      ),
      body: _PageBody(
        children: [
          Text(
            restaurant?.name ?? 'Normal route',
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          if (plan.isStudy) const Text('Simulated trip'),
          const SizedBox(height: 14),
          if (plan.source == TripSource.seattle) tripRouteMap(plan),
          _Panel(
            color: mint,
            children: [
              Text(
                'Arrive ${tripTime(plan.arrival)}',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              Text(plan.destination),
              Text('Arrive by ${tripTime(plan.deadline)}'),
            ],
          ),
          const SizedBox(height: 12),
          if (next != null)
            _Panel(
              icon: Icons.directions_transit_filled_outlined,
              children: [
                Text(
                  afterLunch ? 'After lunch' : 'Next service',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Text(
                  '${next.label} · ${tripTime(next.departure)}',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                if (next.boardStop != null) Text(next.boardStop!),
                if (next.exitStop != null) Text('Exit at ${next.exitStop}'),
              ],
            )
          else
            const _Panel(
              icon: Icons.directions_walk,
              children: [Text('Continue on foot')],
            ),
          if (restaurant != null && !afterLunch) ...[
            const SizedBox(height: 12),
            _Panel(
              icon: Icons.restaurant_outlined,
              children: [
                Text(
                  'Lunch · ${plan.mealMinutes} min',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                if (arrival != null)
                  Text('Reach the restaurant at ${tripTime(arrival)}'),
                if (after != null) ...[
                  Text(
                    'After lunch · ${after.label} at ${tripTime(after.departure)}',
                  ),
                  if (after.boardStop != null) Text(after.boardStop!),
                ] else
                  const Text('Continue on foot after lunch'),
              ],
            ),
          ],
          if (!plan.isStudy) ...[
            const SizedBox(height: 12),
            TripLegDetails(plan: plan),
            if (plan.journeyFare case final fare?)
              Text('Transit fare $fare')
            else if (plan.legs.any((leg) => leg.isTransit) &&
                plan.legs.every((leg) => leg.fare == null))
              const Text('Check fares with your transit agency.'),
            TripAttribution(source: plan.source),
            for (final agency in {
              for (final leg in plan.legs)
                if (leg.agency != null) leg.agency!: leg.agencyUrl,
            }.entries)
              if (agency.value != null &&
                  Uri.tryParse(agency.value!)?.scheme == 'https')
                TextButton(
                  onPressed: () =>
                      openExternal(context, Uri.parse(agency.value!)),
                  child: Text(agency.key),
                )
              else
                Text(agency.key),
          ],
          const SizedBox(height: 16),
          if (!plan.isStudy)
            FilledButton.icon(
              onPressed: () => openExternal(
                context,
                tripDirections(
                  afterLunch && restaurant != null
                      ? mapsEndpoint(
                          restaurant.routingName,
                          restaurant.location,
                        )
                      : mapsEndpoint(plan.origin, plan.originPoint),
                  afterLunch || restaurant == null
                      ? mapsEndpoint(plan.destination, plan.destinationPoint)
                      : mapsEndpoint(
                          restaurant.routingName,
                          restaurant.location,
                        ),
                  onFoot: onFoot,
                ),
              ),
              icon: const Icon(Icons.near_me_outlined),
              label: Text(
                afterLunch || restaurant == null
                    ? (onFoot
                          ? 'Open walking directions'
                          : 'Open onward directions')
                    : 'Open directions to lunch',
              ),
            ),
          if (!afterLunch && restaurant != null) ...[
            if (!plan.isStudy) const SizedBox(height: 8),
            if (!plan.isStudy)
              OutlinedButton(
                onPressed: onAfterLunch,
                child: const Text('Continue after lunch'),
              )
            else
              FilledButton(
                onPressed: onAfterLunch,
                child: const Text('Continue after lunch'),
              ),
          ],
          if (restaurant != null) ...[
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () async {
                final selected = await showModalBottomSheet<bool>(
                  context: context,
                  useSafeArea: true,
                  builder: (context) => Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        FilledButton(
                          onPressed: () => Navigator.pop(context, true),
                          child: const Text('Restaurant closed'),
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton(
                          onPressed: () => Navigator.pop(context, false),
                          child: const Text('Missed a connection'),
                        ),
                      ],
                    ),
                  ),
                );
                if (selected != null && context.mounted) onReport(selected);
              },
              child: Text(
                plan.isStudy ? 'Simulate a disruption' : 'Replan a disruption',
              ),
            ),
          ],
          const SizedBox(height: 8),
          TextButton(onPressed: onNormal, child: const Text('Normal route')),
          if (!inStudy) const Center(child: Text('Eat Mode fee · \$0')),
        ],
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.children, this.color = Colors.white, this.icon});

  final List<Widget> children;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: const Color(0xffd5e1db)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (icon != null) ...[
          Icon(icon, color: teal),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: Column(
            spacing: 6,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: children,
          ),
        ),
      ],
    ),
  );
}

class _PageBody extends StatelessWidget {
  const _PageBody({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 580),
        child: ListView(padding: const EdgeInsets.all(18), children: children),
      ),
    ),
  );
}
