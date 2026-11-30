import 'package:flutter/material.dart';

import '../../data/seattle/seattle_meal_provider.dart';
import '../../domain/trip.dart';
import 'google_dish_photo.dart';
import 'route_map.dart';

class ShortlistScreen extends StatelessWidget {
  const ShortlistScreen({
    super.key,
    required this.plans,
    required this.selected,
    required this.filters,
    required this.onSelect,
    required this.onPreview,
    required this.onEditFilters,
    required this.onMenu,
    required this.onCompare,
    required this.onBack,
    this.dishPhotos = const {},
    this.onPhotos,
  });

  final List<TripPlan> plans;
  final TripPlan selected;
  final MealFilters filters;
  final ValueChanged<TripPlan> onSelect;
  final VoidCallback onPreview;
  final VoidCallback onEditFilters;
  final VoidCallback onMenu;
  final VoidCallback onCompare;
  final VoidCallback onBack;
  final Map<String, DishPhotoSelection> dishPhotos;
  final ValueChanged<TripPlan>? onPhotos;

  @override
  Widget build(BuildContext context) {
    final shownPlans = plans.where((plan) => plan.restaurant != null).toList();
    final selectedNumber =
        shownPlans.indexWhere((plan) => plan.id == selected.id) + 1;
    final alternativeNumber = shownPlans.length == 2 && selectedNumber > 0
        ? 3 - selectedNumber
        : null;
    return Scaffold(
      backgroundColor: plannerBackground,
      appBar: _appBar('Choose a meal stop', onBack),
      body: _PlannerBody(
        children: [
          _routeMap(
            selected,
            overview: true,
            selectedNumber: selectedNumber,
            alternativeNumber: alternativeNumber,
            onSelectMeal: selectedNumber > 0
                ? (number) => onSelect(shownPlans[number - 1])
                : null,
          ),
          const SizedBox(height: 10),
          _RestaurantCards(
            plans: shownPlans,
            selected: selected,
            onSelect: onSelect,
            dishPhotos: dishPhotos,
            onPhotos: onPhotos,
          ),
          if (!selected.isStudy) ...[
            const SizedBox(height: 10),
            if (selected.restaurant?.menuVerified == false)
              const Text('Confirm menu, price and hours before choosing.'),
            TripLegDetails(plan: selected),
            TripAttribution(source: selected.source),
          ],
          const SizedBox(height: 10),
          _Criteria(filters: filters, onEdit: onEditFilters),
          if (selected.restaurant != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: onMenu,
                icon: const Icon(Icons.restaurant_menu),
                label: const Text('View menu'),
                style: _textButtonStyle,
              ),
            ),
        ],
      ),
      bottomNavigationBar: _ActionBar(
        leading: OutlinedButton(
          onPressed: shownPlans.length < 2 ? null : onCompare,
          style: _secondaryStyle,
          child: const Tooltip(
            message: 'Compare stops',
            child: Icon(Icons.compare_arrows, semanticLabel: 'Compare stops'),
          ),
        ),
        trailing: FilledButton(
          onPressed: shownPlans.isEmpty ? null : onPreview,
          style: _primaryStyle,
          child: const Text('Preview trip'),
        ),
        leadingFlex: 2,
        trailingFlex: 7,
      ),
    );
  }
}

class TripPreviewScreen extends StatelessWidget {
  const TripPreviewScreen({
    super.key,
    required this.plan,
    required this.onStart,
    required this.onNormal,
    required this.onBack,
  });

  final TripPlan plan;
  final VoidCallback onStart;
  final VoidCallback onNormal;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: plannerBackground,
    appBar: _appBar('Review the trip', onBack),
    body: _PlannerBody(
      children: [
        _routeMap(plan, overview: false),
        const SizedBox(height: 10),
        _TripSummary(plan: plan),
        if (!plan.isStudy) TripAttribution(source: plan.source),
        if (plan.note case final note?)
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 14, 2, 0),
            child: Text(
              note,
              style: const TextStyle(fontSize: 15, color: plannerMuted),
            ),
          ),
        const SizedBox(height: 10),
        TripLegDetails(
          plan: plan,
          expanded: !plan.isStudy || plan.id != 'xian',
        ),
      ],
    ),
    bottomNavigationBar: _ActionBar(
      leading: OutlinedButton(
        onPressed: onNormal,
        style: _secondaryStyle,
        child: const Text('Normal route', textAlign: TextAlign.center),
      ),
      trailing: FilledButton(
        onPressed: onStart,
        style: _primaryStyle,
        child: const Text('Start'),
      ),
    ),
  );
}

class RestaurantPhoto extends StatelessWidget {
  const RestaurantPhoto({
    super.key,
    required this.restaurant,
    this.borderRadius,
    this.dishPhoto,
  });

  final Restaurant restaurant;
  final double? borderRadius;
  final DishPhotoSelection? dishPhoto;

  @override
  Widget build(BuildContext context) {
    const placeholder = ColoredBox(
      color: plannerMint,
      child: Center(
        child: Icon(Icons.restaurant_outlined, color: plannerTeal, size: 34),
      ),
    );
    final Widget image;
    if (dishPhoto case final selected?) {
      image = GoogleDishImage(uri: selected.media);
    } else if (restaurant.photoAsset case final path?) {
      image = Image.asset(
        path,
        fit: BoxFit.cover,
        excludeFromSemantics: true,
        errorBuilder: (context, error, stack) => placeholder,
      );
    } else if (restaurant.photoUrl case final url?) {
      image = Image.network(
        url,
        fit: BoxFit.cover,
        excludeFromSemantics: true,
        webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
        errorBuilder: (context, error, stack) => placeholder,
      );
    } else {
      image = placeholder;
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius ?? 9),
      child: SizedBox.expand(child: image),
    );
  }
}

AppBar _appBar(String title, VoidCallback onBack) => AppBar(
  backgroundColor: plannerBackground,
  foregroundColor: plannerInk,
  surfaceTintColor: Colors.transparent,
  leading: BackButton(onPressed: onBack),
  title: Text(
    title,
    style: const TextStyle(
      fontFamily: 'Roboto',
      fontSize: 23,
      fontWeight: FontWeight.w800,
    ),
  ),
);

class _PlannerBody extends StatelessWidget {
  const _PlannerBody({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    bottom: false,
    child: Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 5, 16, 18),
          children: children,
        ),
      ),
    ),
  );
}

final _primaryStyle = FilledButton.styleFrom(
  minimumSize: const Size(0, 54),
  backgroundColor: plannerTeal,
  foregroundColor: Colors.white,
  textStyle: const TextStyle(
    fontFamily: 'Roboto',
    fontSize: 19,
    fontWeight: FontWeight.w800,
  ),
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
);

final _secondaryStyle = OutlinedButton.styleFrom(
  minimumSize: const Size(0, 54),
  backgroundColor: Colors.white,
  foregroundColor: plannerTeal,
  side: const BorderSide(color: plannerBorder),
  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
  textStyle: const TextStyle(
    fontFamily: 'Roboto',
    fontSize: 17,
    fontWeight: FontWeight.w800,
  ),
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
);

final _textButtonStyle = TextButton.styleFrom(
  foregroundColor: plannerTeal,
  textStyle: const TextStyle(
    fontFamily: 'Roboto',
    fontSize: 16,
    fontWeight: FontWeight.w700,
  ),
  minimumSize: const Size(48, 48),
);

class _ActionBar extends StatelessWidget {
  const _ActionBar({
    required this.leading,
    required this.trailing,
    this.leadingFlex = 1,
    this.trailingFlex = 1,
  });

  final Widget leading;
  final Widget trailing;
  final int leadingFlex;
  final int trailingFlex;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    minimum: const EdgeInsets.fromLTRB(16, 6, 16, 10),
    child: Align(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 488),
        child: Row(
          children: [
            Expanded(flex: leadingFlex, child: leading),
            const SizedBox(width: 10),
            Expanded(flex: trailingFlex, child: trailing),
          ],
        ),
      ),
    ),
  );
}

class _RestaurantCards extends StatelessWidget {
  const _RestaurantCards({
    required this.plans,
    required this.selected,
    required this.onSelect,
    required this.dishPhotos,
    required this.onPhotos,
  });

  final List<TripPlan> plans;
  final TripPlan selected;
  final ValueChanged<TripPlan> onSelect;
  final Map<String, DishPhotoSelection> dishPhotos;
  final ValueChanged<TripPlan>? onPhotos;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final scaledFont = MediaQuery.textScalerOf(context).scale(16);
      final twoColumns = constraints.maxWidth >= 320 && scaledFont <= 21;
      Widget card(int index) => _RestaurantCard(
        plan: plans[index],
        number: index + 1,
        selected: plans[index].id == selected.id,
        onTap: () => onSelect(plans[index]),
        dishPhoto: dishPhotos[plans[index].id],
        onPhotos: onPhotos == null ? null : () => onPhotos!(plans[index]),
      );

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (
            var index = 0;
            index < plans.length;
            index += twoColumns ? 2 : 1
          ) ...[
            if (index > 0) const SizedBox(height: 9),
            if (twoColumns)
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: card(index)),
                    const SizedBox(width: 9),
                    Expanded(
                      child: index + 1 < plans.length
                          ? card(index + 1)
                          : const SizedBox(),
                    ),
                  ],
                ),
              )
            else
              card(index),
          ],
        ],
      );
    },
  );
}

class _RestaurantCard extends StatelessWidget {
  const _RestaurantCard({
    required this.plan,
    required this.number,
    required this.selected,
    required this.onTap,
    this.dishPhoto,
    this.onPhotos,
  });

  final TripPlan plan;
  final int number;
  final bool selected;
  final VoidCallback onTap;
  final DishPhotoSelection? dishPhoto;
  final VoidCallback? onPhotos;

  @override
  Widget build(BuildContext context) {
    final restaurant = plan.restaurant!;
    final shape = RoundedRectangleBorder(
      side: BorderSide(
        color: selected ? plannerTeal : plannerBorder,
        width: selected ? 2.3 : 1,
      ),
      borderRadius: BorderRadius.circular(15),
    );

    return Semantics(
      container: true,
      button: true,
      selected: selected,
      child: Material(
        color: Colors.white,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          splashColor: plannerMint.withValues(alpha: .55),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(9, 9, 9, 11),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    ExcludeSemantics(
                      child: CircleAvatar(
                        radius: 11,
                        backgroundColor: const Color(0xFF784921),
                        foregroundColor: Colors.white,
                        child: Text(
                          '$number',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                          ),
                          textScaler: TextScaler.noScaling,
                        ),
                      ),
                    ),
                    const SizedBox(width: 5),
                    Expanded(child: Text(restaurant.name, style: _cardTitle)),
                    if (selected)
                      const ExcludeSemantics(
                        child: Icon(
                          Icons.check_circle,
                          size: 15,
                          color: plannerTeal,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                AspectRatio(
                  aspectRatio: 1.68,
                  child: onPhotos == null
                      ? RestaurantPhoto(
                          restaurant: restaurant,
                          dishPhoto: dishPhoto,
                        )
                      : Semantics(
                          button: true,
                          label: 'Photos for ${restaurant.name}',
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(9),
                            child: InkWell(
                              onTap: onPhotos,
                              child: dishPhoto != null
                                  ? RestaurantPhoto(
                                      restaurant: restaurant,
                                      dishPhoto: dishPhoto,
                                    )
                                  : const ColoredBox(
                                      color: plannerMint,
                                      child: Center(
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              Icons.photo_library_outlined,
                                              color: plannerTeal,
                                            ),
                                            Text('Photos', style: _cardText),
                                          ],
                                        ),
                                      ),
                                    ),
                            ),
                          ),
                        ),
                ),
                if (dishPhoto case final chosen?)
                  GoogleDishPhotoCredits(attributions: chosen.attributions),
                const SizedBox(height: 7),
                Text(
                  restaurant.dish,
                  style: _cardText.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 3),
                Text(
                  plan.addedTravelLabel,
                  style: const TextStyle(
                    fontSize: 18,
                    height: 1.13,
                    fontWeight: FontWeight.w800,
                    color: plannerTeal,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  restaurant.price != null
                      ? '\$${restaurant.price} per person'
                      : 'Price unavailable',
                  style: _cardText,
                ),
                const SizedBox(height: 4),
                Text(
                  'Arrive ${tripTime(plan.arrival)}',
                  style: _cardText.copyWith(fontWeight: FontWeight.w800),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

const _cardTitle = TextStyle(
  fontSize: 16,
  height: 1.05,
  fontWeight: FontWeight.w800,
  color: plannerInk,
);
const _cardText = TextStyle(fontSize: 15, height: 1.18, color: plannerInk);

class _Criteria extends StatelessWidget {
  const _Criteria({required this.filters, required this.onEdit});

  final MealFilters filters;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: plannerMint,
      borderRadius: BorderRadius.circular(13),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 1),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '${filters.diet} · \$${filters.maxPrice} max · ${filters.maxWalk} min walk max\n'
              '${filters.minRating.toStringAsFixed(1)}+ rating · ${filters.maxAdded} min detour max',
              style: const TextStyle(
                fontSize: 14,
                height: 1.3,
                color: plannerInk,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          TextButton(
            onPressed: onEdit,
            style: _textButtonStyle,
            child: const Text('Filters'),
          ),
        ],
      ),
    ),
  );
}

class _TripSummary extends StatelessWidget {
  const _TripSummary({required this.plan});

  final TripPlan plan;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: plannerMint,
      borderRadius: BorderRadius.circular(15),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 3,
            children: [
              Text(
                'Arrive ${tripTime(plan.arrival)}',
                style: const TextStyle(
                  fontSize: 24,
                  height: 1.1,
                  fontWeight: FontWeight.w800,
                  color: plannerInk,
                ),
              ),
              Text(
                'By ${tripTime(plan.deadline)}',
                style: _summaryText.copyWith(color: plannerTeal),
              ),
            ],
          ),
          const SizedBox(height: 7),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 10,
            runSpacing: 3,
            children: [
              Text('${plan.walkMinutes} min walk', style: _summaryText),
              Text(plan.addedTravelLabel, style: _summaryText),
            ],
          ),
          if (plan.journeyFare case final fare?)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'Transit fare $fare',
                style: _summaryText.copyWith(color: plannerTeal),
              ),
            ),
        ],
      ),
    ),
  );
}

const _summaryText = TextStyle(
  fontSize: 17,
  height: 1.15,
  color: plannerInk,
  fontWeight: FontWeight.w800,
);

class TripLegDetails extends StatelessWidget {
  const TripLegDetails({super.key, required this.plan, this.expanded = false});

  final TripPlan plan;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    if (plan.legs.isEmpty) return const SizedBox.shrink();
    final mealAfter = _mealAfter(plan);
    final steps = [
      for (final (index, leg) in plan.legs.indexed) ...[
        _LegRow(leg: leg),
        if (plan.mealMinutes > 0 && index == mealAfter)
          _DetailRow(
            icon: Icons.restaurant,
            title: 'Lunch · ${plan.mealMinutes} min',
            detail: plan.restaurant?.name,
          ),
      ],
    ];

    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        initiallyExpanded: expanded,
        leading: const Icon(Icons.route_outlined, color: plannerTeal),
        title: const Text('Trip details', style: _summaryText),
        tilePadding: const EdgeInsets.symmetric(horizontal: 11),
        childrenPadding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
        backgroundColor: Colors.white,
        collapsedBackgroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          side: const BorderSide(color: plannerBorder),
          borderRadius: BorderRadius.circular(12),
        ),
        collapsedShape: RoundedRectangleBorder(
          side: const BorderSide(color: plannerBorder),
          borderRadius: BorderRadius.circular(12),
        ),
        children: steps,
      ),
    );
  }
}

class _LegRow extends StatelessWidget {
  const _LegRow({required this.leg});

  final TripLeg leg;

  @override
  Widget build(BuildContext context) {
    final walking = leg.kind == LegKind.walk;
    final service =
        leg.service ?? (leg.kind == LegKind.bus ? 'Bus' : 'Transit');
    final stops = [leg.boardStop, leg.exitStop].whereType<String>().join(' → ');
    return _DetailRow(
      icon: walking
          ? Icons.directions_walk
          : (leg.kind == LegKind.bus
                ? Icons.directions_bus_outlined
                : Icons.train_outlined),
      title: walking
          ? 'Walk ${leg.minutes} min'
          : '$service · ${leg.minutes} min',
      detail: walking
          ? null
          : [
              tripTime(leg.departure),
              leg.fare,
              leg.agency,
              if (stops.isNotEmpty) stops,
            ].whereType<String>().join(' · '),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.icon, required this.title, this.detail});

  final IconData icon;
  final String title;
  final String? detail;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 3),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(icon, color: plannerTeal, size: 21),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: _cardText.copyWith(fontWeight: FontWeight.w800),
              ),
              if (detail case final label?)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    label,
                    style: _cardText.copyWith(color: plannerMuted),
                  ),
                ),
            ],
          ),
        ),
      ],
    ),
  );
}

PlannerRouteMap _routeMap(
  TripPlan plan, {
  required bool overview,
  int selectedNumber = 2,
  int? alternativeNumber,
  ValueChanged<int>? onSelectMeal,
}) => PlannerRouteMap(
  overview: overview,
  segments: [
    for (final leg in plan.legs)
      MapSegment(
        minutes: leg.minutes,
        service: leg.kind == LegKind.walk
            ? null
            : (leg.service ?? (leg.kind == LegKind.bus ? 'Bus' : 'Transit')),
        departure: leg.kind == LegKind.walk ? null : tripTime(leg.departure),
        fare: leg.fare,
        bus: leg.kind == LegKind.bus,
      ),
  ],
  origin: plan.origin,
  destination: plan.destination,
  mealMinutes: plan.mealMinutes,
  mealAfterSegment: _mealAfter(plan),
  reference: plan.isStudy,
  selectedNumber: selectedNumber,
  alternativeNumber: alternativeNumber,
  onSelectMeal: onSelectMeal,
);

int _mealAfter(TripPlan plan) {
  if (plan.mealStopAfterLeg case final legCount?) return legCount - 1;
  return -1;
}

class TripAttribution extends StatelessWidget {
  const TripAttribution({super.key, required this.source});

  final TripSource source;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Text(
      switch (source) {
        TripSource.google => 'Google Maps',
        TripSource.seattle => '$metroNotice\n$osmNotice',
        TripSource.study => '',
      },
      style: const TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w700,
        color: plannerMuted,
      ),
    ),
  );
}
