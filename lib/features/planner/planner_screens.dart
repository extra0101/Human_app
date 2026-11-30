import 'package:flutter/material.dart';

import '../../data/seattle/seattle_meal_provider.dart';
import '../../domain/trip.dart';
import 'geographic_route_map.dart';
import 'google_dish_photo.dart';
import 'meal_filters_button.dart';
import 'planner_forms.dart' show MealFilterField;
import 'planner_links.dart';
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
    this.onEditCriterion,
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
  final ValueChanged<MealFilterField>? onEditCriterion;
  final VoidCallback onMenu;
  final VoidCallback onCompare;
  final VoidCallback onBack;
  final Map<String, DishPhotoSelection> dishPhotos;
  final ValueChanged<TripPlan>? onPhotos;

  @override
  Widget build(BuildContext context) {
    final inlineActions =
        selected.isStudy && MediaQuery.sizeOf(context).width >= 720;
    final shownPlans = plans.where((plan) => plan.restaurant != null).toList();
    final selectedNumber =
        shownPlans.indexWhere((plan) => plan.id == selected.id) + 1;
    final alternativeNumber = shownPlans.length == 2 && selectedNumber > 0
        ? 3 - selectedNumber
        : null;
    final actions = _ActionBar(
      inline: inlineActions,
      leading: OutlinedButton(
        onPressed: shownPlans.length < 2 ? null : onCompare,
        style: _secondaryStyle,
        child: const Tooltip(
          message: 'Compare stops',
          child: Icon(
            Icons.compare_arrows,
            semanticLabel: 'Compare stops',
            size: 32,
          ),
        ),
      ),
      trailing: FilledButton(
        onPressed: shownPlans.isEmpty ? null : onPreview,
        style: _primaryStyle,
        child: const Text('Preview trip'),
      ),
      leadingFlex: 2,
      trailingFlex: 7,
    );
    return Scaffold(
      backgroundColor: plannerBackground,
      appBar: _appBar(
        'Meal stops',
        onBack,
        trailing: MealFiltersButton(onPressed: onEditFilters),
      ),
      body: _PlannerBody(
        children: [
          tripRouteMap(
            selected,
            overview: true,
            selectedNumber: selectedNumber,
            alternativeNumber: alternativeNumber,
            onSelectMeal: selectedNumber > 0
                ? (number) => onSelect(shownPlans[number - 1])
                : null,
          ),
          const SizedBox(height: 14),
          _RestaurantCards(
            plans: shownPlans,
            selected: selected,
            onSelect: onSelect,
            dishPhotos: dishPhotos,
            onPhotos: onPhotos,
          ),
          if (inlineActions) ...[const SizedBox(height: 5), actions],
          if (!selected.isStudy) ...[
            const SizedBox(height: 10),
            if (selected.restaurant?.menuVerified == false)
              const Text('Confirm menu, price and hours before choosing.'),
            TripLegDetails(plan: selected),
            TripAttribution(source: selected.source),
          ],
          const SizedBox(height: 10),
          _Criteria(
            filters: filters,
            onEdit: onEditCriterion ?? (_) => onEditFilters(),
          ),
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
      bottomNavigationBar: inlineActions ? null : actions,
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
    this.allergyNote = '',
  });

  final TripPlan plan;
  final VoidCallback onStart;
  final VoidCallback onNormal;
  final VoidCallback onBack;
  final String allergyNote;

  @override
  Widget build(BuildContext context) {
    final inlineActions =
        plan.isStudy && MediaQuery.sizeOf(context).width >= 720;
    final actions = _ActionBar(
      inline: inlineActions,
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
    );
    return Scaffold(
      backgroundColor: plannerBackground,
      appBar: _appBar('Review the trip', onBack),
      body: _PlannerBody(
        children: [
          tripRouteMap(plan, overview: false),
          const SizedBox(height: 10),
          _TripSummary(plan: plan),
          if (allergyNote.isNotEmpty) AllergyReminder(note: allergyNote),
          if (inlineActions) ...[const SizedBox(height: 10), actions],
          if (!plan.isStudy) TripAttribution(source: plan.source),
          if (plan.note case final note?)
            Padding(
              padding: const EdgeInsets.fromLTRB(2, 14, 2, 0),
              child: Text(
                note,
                style: const TextStyle(fontSize: 17, color: plannerMuted),
              ),
            ),
          const SizedBox(height: 10),
          TripLegDetails(
            plan: plan,
            expanded: !plan.isStudy || plan.id != 'xian',
          ),
        ],
      ),
      bottomNavigationBar: inlineActions ? null : actions,
    );
  }
}

class AllergyReminder extends StatelessWidget {
  const AllergyReminder({super.key, required this.note});

  final String note;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Card(
      color: plannerMint,
      child: ListTile(
        leading: const Icon(
          Icons.health_and_safety_outlined,
          color: plannerTeal,
          size: 26,
        ),
        title: Text(note, style: Theme.of(context).textTheme.titleMedium),
        subtitle: const Text('Allergy note · Confirm with the restaurant.'),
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

class RestaurantPhotoCredit extends StatelessWidget {
  const RestaurantPhotoCredit({super.key, required this.restaurant});

  final Restaurant restaurant;

  @override
  Widget build(BuildContext context) {
    final credit = restaurant.photoCredit;
    final link = webLink(restaurant.photoCreditUrl);
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(
      color: plannerMuted,
      decoration: link == null ? null : TextDecoration.underline,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (restaurant.photoExample)
          Padding(
            padding: const EdgeInsets.only(top: 5),
            child: Text(
              restaurant.photoCategoryDefault
                  ? 'Category example'
                  : 'Dish example',
              style: const TextStyle(
                color: plannerTeal,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        if (credit != null)
          if (link == null)
            Text(credit, style: style)
          else
            TextButton(
              onPressed: () => openExternal(context, link),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 3),
                alignment: Alignment.centerLeft,
                minimumSize: const Size(0, 32),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(credit, textAlign: TextAlign.left, style: style),
            ),
      ],
    );
  }
}

AppBar _appBar(String title, VoidCallback onBack, {Widget? trailing}) => AppBar(
  backgroundColor: plannerBackground,
  foregroundColor: plannerInk,
  surfaceTintColor: Colors.transparent,
  automaticallyImplyLeading: false,
  titleSpacing: 0,
  toolbarHeight: 66,
  title: Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: _plannerWidth),
      child: Row(
        children: [
          BackButton(onPressed: onBack),
          Expanded(
            child: Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: 'Roboto',
                fontSize: 25,
                height: 1.05,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          if (trailing != null)
            Padding(
              padding: const EdgeInsets.only(left: 8, right: _plannerInset),
              child: trailing,
            ),
        ],
      ),
    ),
  ),
);

const _plannerWidth = 520.0;
const _plannerInset = 16.0;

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
        constraints: const BoxConstraints(maxWidth: _plannerWidth),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            _plannerInset,
            5,
            _plannerInset,
            18,
          ),
          children: children,
        ),
      ),
    ),
  );
}

final _primaryStyle = FilledButton.styleFrom(
  minimumSize: const Size(0, 66),
  visualDensity: VisualDensity.standard,
  backgroundColor: plannerTeal,
  foregroundColor: Colors.white,
  textStyle: const TextStyle(
    fontFamily: 'Roboto',
    fontSize: 24,
    fontWeight: FontWeight.w800,
  ),
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
);

final _secondaryStyle = OutlinedButton.styleFrom(
  minimumSize: const Size(0, 66),
  visualDensity: VisualDensity.standard,
  backgroundColor: Colors.white,
  foregroundColor: plannerTeal,
  side: const BorderSide(color: plannerBorder),
  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
  textStyle: const TextStyle(
    fontFamily: 'Roboto',
    fontSize: 20,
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
    required this.inline,
    this.leadingFlex = 1,
    this.trailingFlex = 1,
  });

  final Widget leading;
  final Widget trailing;
  final bool inline;
  final int leadingFlex;
  final int trailingFlex;

  @override
  Widget build(BuildContext context) {
    final buttons = Row(
      children: [
        Expanded(flex: leadingFlex, child: leading),
        const SizedBox(width: 12),
        Expanded(flex: trailingFlex, child: trailing),
      ],
    );
    if (inline) return buttons;
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(_plannerInset, 6, _plannerInset, 10),
      child: Align(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: _plannerWidth - 2 * _plannerInset,
          ),
          child: buttons,
        ),
      ),
    );
  }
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
      final cardWidth = twoColumns
          ? (constraints.maxWidth - 14) / 2
          : constraints.maxWidth;
      final scale = (cardWidth / 237).clamp(.76, 1.0);
      Widget card(int index) => _RestaurantCard(
        plan: plans[index],
        number: index + 1,
        selected: plans[index].id == selected.id,
        onTap: () => onSelect(plans[index]),
        scale: scale,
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
                    const SizedBox(width: 14),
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
    required this.scale,
    this.dishPhoto,
    this.onPhotos,
  });

  final TripPlan plan;
  final int number;
  final bool selected;
  final VoidCallback onTap;
  final double scale;
  final DishPhotoSelection? dishPhoto;
  final VoidCallback? onPhotos;

  @override
  Widget build(BuildContext context) {
    final restaurant = plan.restaurant!;
    final hasPhoto = dishPhoto != null || restaurant.hasPhoto;
    final image = hasPhoto || onPhotos == null
        ? RestaurantPhoto(restaurant: restaurant, dishPhoto: dishPhoto)
        : const ColoredBox(
            color: plannerMint,
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.photo_library_outlined, color: plannerTeal),
                  Text('Photos', style: _cardText),
                ],
              ),
            ),
          );
    final title = TextStyle(
      fontSize: 23 * scale,
      height: 1.05,
      fontWeight: FontWeight.w800,
      color: plannerInk,
    );
    final cardText = _cardText.copyWith(fontSize: 24 * scale);
    final detail = cardText.copyWith(
      fontSize: 22 * scale,
      fontWeight: FontWeight.w800,
    );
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
            padding: EdgeInsets.fromLTRB(
              14 * scale,
              15 * scale,
              14 * scale,
              17 * scale,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    ExcludeSemantics(
                      child: CircleAvatar(
                        radius: 16 * scale,
                        backgroundColor: const Color(0xFF784921),
                        foregroundColor: Colors.white,
                        child: Text(
                          '$number',
                          style: TextStyle(
                            fontSize: 20 * scale,
                            fontWeight: FontWeight.w800,
                          ),
                          textScaler: TextScaler.noScaling,
                        ),
                      ),
                    ),
                    SizedBox(width: 6 * scale),
                    Expanded(child: Text(restaurant.name, style: title)),
                    if (selected)
                      ExcludeSemantics(
                        child: Icon(
                          Icons.check_circle,
                          size: 19 * scale,
                          color: plannerTeal,
                        ),
                      ),
                  ],
                ),
                SizedBox(height: 16 * scale),
                AspectRatio(
                  aspectRatio: 1.68,
                  child: onPhotos == null
                      ? image
                      : Semantics(
                          button: true,
                          label: 'Photos for ${restaurant.name}',
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(9),
                            child: InkWell(onTap: onPhotos, child: image),
                          ),
                        ),
                ),
                if (dishPhoto case final chosen?)
                  GoogleDishPhotoCredits(attributions: chosen.attributions)
                else if (hasPhoto && !plan.isStudy)
                  RestaurantPhotoCredit(restaurant: restaurant),
                SizedBox(height: 12 * scale),
                Text(restaurant.dish, style: detail),
                SizedBox(height: 5 * scale),
                Text(
                  plan.addedTravelLabel,
                  style: TextStyle(
                    fontSize: 26 * scale,
                    height: 1.13,
                    fontWeight: FontWeight.w800,
                    color: plannerTeal,
                  ),
                ),
                SizedBox(height: 5 * scale),
                Text(
                  restaurant.price != null
                      ? '\$${restaurant.price} per person'
                      : 'Price unavailable',
                  style: cardText,
                ),
                SizedBox(height: 6 * scale),
                Text('Arrive ${tripTime(plan.arrival)}', style: detail),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

const _cardText = TextStyle(fontSize: 17, height: 1.18, color: plannerInk);

class _Criteria extends StatelessWidget {
  const _Criteria({required this.filters, required this.onEdit});

  final MealFilters filters;
  final ValueChanged<MealFilterField> onEdit;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      const gap = 8.0;
      final largeText = MediaQuery.textScalerOf(context).scale(16) > 19;
      final columns = constraints.maxWidth >= 340 && !largeText ? 3 : 2;
      final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
      final criteria = [
        (MealFilterField.diet, 'Food', filters.diet),
        (
          MealFilterField.allergy,
          'Allergy note',
          filters.allergyNote.isEmpty ? 'None entered' : 'Note added',
        ),
        (
          MealFilterField.addedTravel,
          'Added travel',
          '${filters.maxAdded} min max',
        ),
        (MealFilterField.walking, 'Walking', '${filters.maxWalk} min max'),
        (MealFilterField.price, 'Price / person', '\$${filters.maxPrice} max'),
        (
          MealFilterField.rating,
          'Rating',
          '${filters.minRating.toStringAsFixed(1)}+',
        ),
      ];
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final (field, label, value) in criteria)
            SizedBox(
              width: width,
              child: OutlinedButton(
                onPressed: () => onEdit(field),
                style: OutlinedButton.styleFrom(
                  backgroundColor: field == MealFilterField.diet
                      ? plannerMint
                      : Colors.white,
                  foregroundColor: plannerTeal,
                  minimumSize: const Size(0, 72),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 8,
                  ),
                  side: const BorderSide(color: plannerBorder),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Column(
                  children: [
                    Stack(
                      children: [
                        Align(
                          child: Icon(field.icon, size: 24, color: plannerTeal),
                        ),
                        const Align(
                          alignment: Alignment.centerRight,
                          child: Icon(Icons.expand_more, size: 18),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      label,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: plannerMuted,
                      ),
                    ),
                    Text(
                      value,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: plannerInk,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      );
    },
  );
}

class _TripSummary extends StatelessWidget {
  const _TripSummary({required this.plan});

  final TripPlan plan;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width - 2 * _plannerInset;
    final scale = (width / (_plannerWidth - 2 * _plannerInset)).clamp(.76, 1.0);
    final summary = _summaryText.copyWith(fontSize: 25 * scale);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: plannerMint,
        borderRadius: BorderRadius.circular(15),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20 * scale,
          16 * scale,
          20 * scale,
          19 * scale,
        ),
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
                  style: _summaryText.copyWith(fontSize: 34 * scale),
                ),
                Text(
                  'By ${tripTime(plan.deadline)}',
                  style: summary.copyWith(color: plannerTeal),
                ),
              ],
            ),
            SizedBox(height: 10 * scale),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 10,
              runSpacing: 3,
              children: [
                Text('${plan.walkMinutes} min walk', style: summary),
                Text(plan.addedTravelLabel, style: summary),
              ],
            ),
            if (plan.journeyFare case final fare?)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'Transit fare $fare',
                  style: summary.copyWith(color: plannerTeal),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

const _summaryText = TextStyle(
  fontSize: 18,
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
        _LegRow(leg: leg, walkLabel: plan.walkLabel(index)),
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
  const _LegRow({required this.leg, required this.walkLabel});

  final TripLeg leg;
  final String walkLabel;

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
      title: walking && walkLabel == 'Walk'
          ? 'Walk ${leg.minutes} min'
          : '${walking ? walkLabel : service} · ${leg.minutes} min',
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
    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 3),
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
                  padding: const EdgeInsets.only(top: 4),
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

Widget tripRouteMap(
  TripPlan plan, {
  bool overview = false,
  int selectedNumber = 2,
  int? alternativeNumber,
  ValueChanged<int>? onSelectMeal,
}) {
  if (plan.source == TripSource.seattle) {
    return GeographicRouteMap(plan: plan, overview: overview);
  }
  if (plan.source == TripSource.google) {
    return Builder(
      builder: (context) {
        final meal = plan.restaurant;
        Widget directions(String from, String to, String title) =>
            OutlinedButton.icon(
              onPressed: () => openExternal(
                context,
                tripDirections(
                  from,
                  to,
                  onFoot: plan.legs.every((leg) => !leg.isTransit),
                ),
              ),
              icon: const Icon(Icons.map_outlined),
              label: Text(title),
            );
        return meal == null
            ? directions(
                plan.origin,
                plan.destination,
                'Open map in Google Maps',
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 8,
                children: [
                  directions(plan.origin, meal.routingName, 'Map to lunch'),
                  directions(
                    meal.routingName,
                    plan.destination,
                    'Map after lunch',
                  ),
                ],
              );
      },
    );
  }
  return PlannerRouteMap(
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
    selectedNumber: selectedNumber,
    alternativeNumber: alternativeNumber,
    onSelectMeal: onSelectMeal,
  );
}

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
