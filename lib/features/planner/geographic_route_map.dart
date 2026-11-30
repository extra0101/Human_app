import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../data/seattle/street_map.dart';
import '../../domain/trip.dart';
import 'planner_links.dart';
import 'route_map.dart';

const _mapLand = Color(0xffedf2e9);
const _mapWater = Color(0xffd6e9ee);
const _mapPark = Color(0xffdbe8d6);
const _roadEdge = Color(0xffd4dfd8);
const _mapName = Color(0xff536763);

class GeographicRouteMap extends StatefulWidget {
  const GeographicRouteMap({
    super.key,
    required this.plan,
    this.overview = false,
  });

  final TripPlan plan;
  final bool overview;

  @override
  State<GeographicRouteMap> createState() => _GeographicRouteMapState();
}

class _GeographicRouteMapState extends State<GeographicRouteMap> {
  late List<GeoPoint> points = _points();
  Rect? loadedBounds;
  Future<List<SeattleMapStreet>>? streets;

  List<GeoPoint> _points() => [
    ?widget.plan.originPoint,
    ?widget.plan.restaurant?.location,
    ?widget.plan.destinationPoint,
    for (final leg in widget.plan.legs) ...[
      ?leg.boardPoint,
      ...leg.path,
      ?leg.exitPoint,
    ],
  ];

  @override
  void didUpdateWidget(covariant GeographicRouteMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.plan != widget.plan) points = _points();
  }

  Future<List<SeattleMapStreet>> _load(Rect bounds) {
    if (loadedBounds != bounds) {
      loadedBounds = bounds;
      streets = SeattleStreetMap.shared.load(
        latitudeMin: -bounds.bottom,
        longitudeMin: bounds.left,
        latitudeMax: -bounds.top,
        longitudeMax: bounds.right,
      );
    }
    return streets!;
  }

  @override
  Widget build(BuildContext context) {
    final plan = widget.plan;
    if (points.isEmpty) return const Text('Route map unavailable');
    final referenceScale = MediaQuery.textScalerOf(context).scale(18) / 18;
    final stops = plan.legs
        .where((leg) => leg.isTransit)
        .expand((leg) => [leg.boardStop, leg.exitStop])
        .whereType<String>()
        .toSet();
    final lunch = plan.restaurant == null
        ? null
        : 'Lunch ${plan.mealMinutes} minutes';
    final lunchAfter = plan.mealStopAfterLeg ?? plan.legs.length;
    final description = [
      plan.origin,
      if (lunchAfter == 0) ?lunch,
      for (final (index, leg) in plan.legs.indexed) ...[
        leg.isTransit
            ? [
                leg.label,
                tripTime(leg.departure),
                '${leg.minutes} minutes',
                leg.fare,
              ].whereType<String>().join(', ')
            : '${plan.walkLabel(index)} ${leg.minutes} minutes',
        if (index + 1 == lunchAfter) ?lunch,
      ],
      plan.destination,
      if (stops.isNotEmpty) 'Stops: ${stops.join('; ')}',
    ].join('. ');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final extraLegs = math.max(0, plan.legs.length - 3);
            final height =
                math.max(widget.overview ? 265.0 : 350.0, width * .83) +
                extraLegs * 32 +
                45 * math.max(0.0, referenceScale - 1);
            final view = _MapView(points, Size(width, height));
            return FutureBuilder<List<SeattleMapStreet>>(
              future: _load(view.bounds),
              builder: (context, snapshot) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(15),
                    child: Semantics(
                      label: 'Street map. $description',
                      image: true,
                      child: CustomPaint(
                        size: Size(width, height),
                        painter: _GeographicPainter(
                          plan,
                          view,
                          snapshot.data ?? const [],
                          textSize:
                              (width >= 450 ? 21 : 18) *
                              referenceScale.clamp(1.0, 1.45),
                        ),
                      ),
                    ),
                  ),
                  if (snapshot.connectionState != ConnectionState.done)
                    const LinearProgressIndicator(minHeight: 2)
                  else if (snapshot.hasError || snapshot.data!.isEmpty)
                    const Text('Street detail unavailable for this view.'),
                ],
              ),
            );
          },
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: () => openExternal(
              context,
              Uri.https('www.openstreetmap.org', '/copyright'),
            ),
            style: TextButton.styleFrom(
              foregroundColor: plannerMuted,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              minimumSize: const Size(0, 30),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text('© OpenStreetMap contributors'),
          ),
        ),
        if (plan.legs.any((leg) => leg.isTransit && leg.path.length < 2))
          const Text('Path unavailable for some transit segments.'),
        if (plan.legs.any((leg) => leg.fare != null))
          const Text('Adult single-ride fares · Transfer credit may apply.'),
      ],
    );
  }
}

class _MapView {
  factory _MapView(List<GeoPoint> points, Size size) {
    var west = points.first.longitude;
    var east = west;
    var south = points.first.latitude;
    var north = south;
    for (final point in points.skip(1)) {
      west = math.min(west, point.longitude);
      east = math.max(east, point.longitude);
      south = math.min(south, point.latitude);
      north = math.max(north, point.latitude);
    }
    final center = Offset((west + east) / 2, -(south + north) / 2);
    final cosine = math.cos(center.dy * math.pi / 180);
    final usableWidth = math.max(1, size.width - 104);
    final usableHeight = math.max(1, size.height - 106);
    final scale = math.min(
      usableWidth / math.max(.0014, (east - west) * cosine),
      usableHeight / math.max(.0014, north - south),
    );
    return _MapView._(size, center, scale, cosine);
  }

  const _MapView._(this.size, this.center, this.scale, this.cosine);
  final Size size;
  final Offset center;
  final double scale;
  final double cosine;

  Rect get bounds => Rect.fromCenter(
    center: center,
    width: size.width / (scale * cosine),
    height: size.height / scale,
  );

  Offset project(GeoPoint point) => Offset(
    size.width / 2 + (point.longitude - center.dx) * scale * cosine,
    size.height / 2 + (-point.latitude - center.dy) * scale,
  );
}

class _GeographicPainter extends CustomPainter {
  const _GeographicPainter(
    this.plan,
    this.view,
    this.streets, {
    required this.textSize,
  });

  final TripPlan plan;
  final _MapView view;
  final List<SeattleMapStreet> streets;
  final double textSize;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawColor(_mapLand, BlendMode.src);
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    final streetCaptions = _drawStreets(canvas);

    final routes = [
      for (final leg in plan.legs)
        (leg: leg, points: leg.path.map(view.project).toList(growable: false)),
    ];
    final routeSamples = <Offset>[];
    for (final route in routes) {
      if (route.points.length < 2) continue;
      final path = _line(route.points);
      _drawLeg(canvas, path, route.leg, routeSamples);
    }

    final labeler = _MapLabels(size, routeSamples, textSize);
    for (final leg in plan.legs.where((leg) => leg.isTransit)) {
      for (final point in [
        leg.boardPoint ?? leg.path.firstOrNull,
        leg.exitPoint ?? leg.path.lastOrNull,
      ].whereType<GeoPoint>()) {
        final at = view.project(point);
        final outline = leg.kind == LegKind.bus
            ? busRouteOutline
            : railRouteOutline;
        _circle(canvas, at, 8, Colors.white, outline);
        canvas.drawCircle(at, 3.5, Paint()..color = outline);
        labeler.reserve(at, 10);
      }
    }

    final first = plan.legs.firstOrNull;
    final last = plan.legs.lastOrNull;
    final originPoint =
        first?.boardPoint ?? first?.path.firstOrNull ?? plan.originPoint;
    final destinationPoint =
        last?.exitPoint ?? last?.path.lastOrNull ?? plan.destinationPoint;
    for (final point in [originPoint, destinationPoint].whereType<GeoPoint>()) {
      final at = view.project(point);
      _circle(canvas, at, 7, plannerInk, Colors.white);
      labeler.reserve(at, 9);
    }

    final meal = plan.restaurant?.location;
    if (meal != null) {
      final at = view.project(meal);
      _circle(canvas, at, 13, plannerTeal, Colors.white);
      final icon = Icons.restaurant;
      _text(
        TextSpan(
          text: String.fromCharCode(icon.codePoint),
          style: TextStyle(
            fontFamily: icon.fontFamily,
            package: icon.fontPackage,
            fontSize: 17,
            color: Colors.white,
          ),
        ),
        28,
      ).paint(canvas, at.translate(-8.5, -8.5));
      labeler.reserve(at, 16);
    }

    for (final (index, route) in routes.indexed) {
      final anchors = _anchors(route.points);
      if (anchors.isEmpty && route.leg.boardPoint != null) {
        anchors.add(view.project(route.leg.boardPoint!));
      }
      if (anchors.isNotEmpty) {
        labeler.segment(route.leg, anchors, walkLabel: plan.walkLabel(index));
      }
    }
    if (meal != null) {
      labeler.place(
        TextSpan(text: 'Lunch ${plan.mealMinutes} min'),
        [view.project(meal)],
        color: plannerTeal,
        leader: true,
      );
    }
    if (originPoint != null) {
      labeler.place(TextSpan(text: plan.origin), [view.project(originPoint)]);
    }
    if (destinationPoint != null) {
      labeler.place(TextSpan(text: plan.destination), [
        view.project(destinationPoint),
      ]);
    }
    for (final caption in streetCaptions) {
      labeler.street(caption.$1, caption.$2);
    }
    labeler.paint(canvas);
    canvas.restore();
  }

  List<(String, Offset)> _drawStreets(Canvas canvas) {
    final captions = <(String, Offset)>[];
    final usedNames = <String>{};
    for (final kind in const [
      SeattleMapKind.water,
      SeattleMapKind.park,
      SeattleMapKind.shoreline,
      SeattleMapKind.path,
      SeattleMapKind.local,
      SeattleMapKind.major,
    ]) {
      for (final street in streets.where((street) => street.kind == kind)) {
        if (street.points.isEmpty) continue;
        final points = street.points.map(view.project).toList(growable: false);
        final line = _line(points);
        switch (kind) {
          case SeattleMapKind.water:
          case SeattleMapKind.park:
            line.close();
            canvas.drawPath(
              line,
              Paint()
                ..color = kind == SeattleMapKind.water ? _mapWater : _mapPark,
            );
          case SeattleMapKind.shoreline:
            _stroke(canvas, line, const Color(0xffa3c9d0), 1.65);
          case SeattleMapKind.major:
            _stroke(canvas, line, _roadEdge, 4.5);
            _stroke(canvas, line, const Color(0xfffffdf4), 3);
          case SeattleMapKind.local:
            _stroke(canvas, line, Colors.white, 1.6);
          case SeattleMapKind.path:
            _stroke(canvas, line, const Color(0xfff8faf6), 1);
        }
        final name = street.name;
        final needsName =
            view.scale > 13000 &&
            (kind == SeattleMapKind.major || kind == SeattleMapKind.local);
        if (name == null || name.isEmpty || !needsName) continue;
        final middle = points[points.length ~/ 2];
        if ((Offset.zero & view.size).deflate(14).contains(middle) &&
            usedNames.add(name)) {
          captions.add((name, middle));
        }
      }
    }
    return captions;
  }

  void _drawLeg(Canvas canvas, Path path, TripLeg leg, List<Offset> samples) {
    _stroke(canvas, path, Colors.white, leg.isTransit ? 13 : 9);
    if (leg.isTransit) {
      final bus = leg.kind == LegKind.bus;
      _stroke(canvas, path, bus ? busRouteOutline : railRouteOutline, 9);
      _stroke(canvas, path, bus ? busRoute : railRoute, 6);
    }
    for (final metric in path.computeMetrics()) {
      for (var distance = 0.0; distance <= metric.length; distance += 7) {
        final at = metric.getTangentForOffset(distance)?.position;
        if (at == null) continue;
        samples.add(at);
        if (!leg.isTransit) {
          canvas.drawCircle(at, 2.6, Paint()..color = walkRoute);
        }
      }
    }
  }

  List<Offset> _anchors(List<Offset> points) {
    if (points.isEmpty) return [];
    final metric = _line(points).computeMetrics().firstOrNull;
    if (metric == null) return [points.first];
    return [
      for (final fraction in [.5, .32, .68, .18, .82])
        if (metric.getTangentForOffset(metric.length * fraction)
            case final end?)
          end.position,
    ];
  }

  @override
  bool shouldRepaint(covariant _GeographicPainter oldDelegate) =>
      oldDelegate.plan != plan ||
      oldDelegate.view.bounds != view.bounds ||
      oldDelegate.streets != streets ||
      oldDelegate.textSize != textSize;
}

class _MapLabels {
  _MapLabels(Size size, this.route, this.fontSize)
    : viewport = (Offset.zero & size).deflate(10);

  static const _routeLabelClearance = 9.0;
  static const _streetLabelClearance = 6.0;

  final Rect viewport;
  final List<Offset> route;
  final double fontSize;
  final occupied = <Rect>[];
  final labels = <(TextPainter, TextPainter, Rect, Offset?)>[];

  void reserve(Offset at, double radius) =>
      occupied.add(Rect.fromCircle(center: at, radius: radius));

  void segment(TripLeg leg, List<Offset> anchors, {required String walkLabel}) {
    if (!leg.isTransit) {
      final time = '${leg.minutes}\u00a0min';
      final caption = walkLabel.replaceFirst('Walk to ', 'To ');
      place(
        TextSpan(text: caption == 'Walk' ? 'Walk $time' : '$caption · $time'),
        anchors,
        color: walkRoute,
        leader: true,
      );
      return;
    }
    place(
      TextSpan(
        children: [
          TextSpan(text: leg.label),
          if (leg.fare case final fare?)
            TextSpan(
              text: '  $fare',
              style: TextStyle(fontSize: fontSize - 2, color: plannerTeal),
            ),
          TextSpan(
            text: '\n${tripTime(leg.departure)}  ${leg.minutes} min',
            style: TextStyle(fontSize: fontSize - 1),
          ),
        ],
      ),
      anchors,
      leader: true,
    );
  }

  void place(
    TextSpan span,
    List<Offset> anchors, {
    Color color = plannerInk,
    bool leader = false,
  }) {
    final line = _styled(
      span,
      fontSize,
      color,
      height: 1.24,
      letterSpacing: .2,
    );
    final maxWidth = math.min(viewport.width * .66, 246.0);
    final painter = _text(line, maxWidth);
    Rect? best;
    Offset? source;
    var bestScore = double.infinity;
    for (final (index, anchor) in anchors.indexed) {
      for (final distance in const [20.0, 32.0, 48.0, 70.0, 96.0, 110.0]) {
        for (final direction in const [
          Offset(0, -1),
          Offset(1, 0),
          Offset(-1, 0),
          Offset(0, 1),
          Offset(1, -1),
          Offset(-1, -1),
          Offset(1, 1),
          Offset(-1, 1),
        ]) {
          final dx = direction.dx * (painter.width / 2 + distance);
          final dy = direction.dy * (painter.height / 2 + distance);
          final center = anchor.translate(dx, dy);
          final candidate = Rect.fromLTWH(
            (center.dx - painter.width / 2).clamp(
              viewport.left,
              viewport.right - painter.width,
            ),
            (center.dy - painter.height / 2).clamp(
              viewport.top,
              math.max(viewport.top, viewport.bottom - painter.height),
            ),
            painter.width,
            painter.height,
          );
          final margin = candidate.inflate(_routeLabelClearance);
          var score =
              (candidate.center - center).distance + distance + index * 5;
          for (final rect in occupied.where(margin.overlaps)) {
            final overlap = margin.intersect(rect);
            score += 350 + overlap.width * overlap.height;
          }
          score += 24 * route.where(margin.contains).length;
          if (score < bestScore) {
            bestScore = score;
            source = anchor;
            best = candidate;
          }
        }
      }
    }
    if (best != null) {
      _add(line, painter, best, leader ? source : null, maxWidth);
    }
  }

  void street(String name, Offset point) {
    final line = _styled(TextSpan(text: name), 12, _mapName);
    const maxWidth = 138.0;
    final painter = _text(line, maxWidth, lines: 1);
    final rect = Rect.fromCenter(
      center: point,
      width: painter.width,
      height: painter.height,
    );
    final margin = rect.inflate(_streetLabelClearance);
    if (!viewport.contains(margin.topLeft) ||
        !viewport.contains(margin.bottomRight) ||
        occupied.any(margin.overlaps) ||
        route.any(margin.contains)) {
      return;
    }
    _add(line, painter, rect, null, maxWidth, lines: 1);
  }

  void _add(
    TextSpan line,
    TextPainter painter,
    Rect rect,
    Offset? source,
    double maxWidth, {
    int lines = 3,
  }) {
    occupied.add(rect);
    labels.add((
      painter,
      _text(_halo(line), maxWidth, lines: lines),
      rect,
      source,
    ));
  }

  void paint(Canvas canvas) {
    for (final (_, _, rect, source) in labels) {
      if (source == null || rect.inflate(8).contains(source)) continue;
      final edge = Offset(
        source.dx.clamp(rect.left, rect.right),
        source.dy.clamp(rect.top, rect.bottom),
      );
      final delta = source - edge;
      final direction = delta / delta.distance;
      final from = edge + direction * 3;
      final tip = source - direction * 5;
      final wing = Offset(-direction.dy, direction.dx) * 3.5;
      _stroke(canvas, _line([from, tip]), routeCallout, 1.6);
      _stroke(
        canvas,
        _line([tip - direction * 5 + wing, tip, tip - direction * 5 - wing]),
        routeCallout,
        1.6,
      );
    }
    for (final (text, halo, rect, _) in labels) {
      halo.paint(canvas, rect.topLeft);
      text.paint(canvas, rect.topLeft);
    }
  }
}

TextSpan _styled(
  TextSpan span,
  double fontSize,
  Color color, {
  double height = 1.15,
  double letterSpacing = 0,
}) => TextSpan(
  style: TextStyle(
    fontFamily: 'Roboto',
    fontSize: fontSize,
    fontWeight: FontWeight.w700,
    height: height,
    letterSpacing: letterSpacing,
    color: color,
  ),
  children: [span],
);

TextSpan _halo(TextSpan span) {
  final paint = Paint()
    ..color = const Color(0xfafffef9)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 3.3
    ..strokeJoin = StrokeJoin.round;
  final style = span.style;
  return TextSpan(
    text: span.text,
    style: TextStyle(
      fontFamily: style?.fontFamily,
      fontSize: style?.fontSize,
      fontWeight: style?.fontWeight,
      height: style?.height,
      letterSpacing: style?.letterSpacing,
      foreground: paint,
    ),
    children: span.children
        ?.cast<TextSpan>()
        .map(_halo)
        .toList(growable: false),
  );
}

TextPainter _text(TextSpan text, double width, {int lines = 3}) => TextPainter(
  text: text,
  textDirection: TextDirection.ltr,
  maxLines: lines,
  ellipsis: '…',
)..layout(maxWidth: width);

Path _line(List<Offset> points) {
  final path = Path()..moveTo(points.first.dx, points.first.dy);
  for (final point in points.skip(1)) {
    path.lineTo(point.dx, point.dy);
  }
  return path;
}

void _stroke(Canvas canvas, Path path, Color color, double width) =>
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = color,
    );

void _circle(Canvas canvas, Offset at, double radius, Color color, Color edge) {
  canvas.drawCircle(at, radius, Paint()..color = edge);
  canvas.drawCircle(at, radius - 2, Paint()..color = color);
}
