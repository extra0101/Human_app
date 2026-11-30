import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app/theme.dart' show ink, teal;

const plannerInk = ink;
const plannerTeal = teal;
const plannerMint = Color(0xFFE5F2ED);
const plannerMuted = Color(0xFF40565A);
const plannerBorder = Color(0xFFCBDDD6);
const plannerBackground = Color(0xFFEFF4F2);

const _land = Color(0xFFEDF2E9);
const _water = Color(0xFFDFEDF0);
const _park = Color(0xFFDDE9D9);
const busRoute = Color(0xFFFFC435);
const busRouteOutline = Color(0xFF795600);
const railRoute = Color(0xFF4D76C0);
const railRouteOutline = Color(0xFF213E72);
const walkRoute = Color(0xFF125C56);
const routeCallout = Color(0xFFA72F2F);
const _other = Color(0xFF784921);

class MapSegment {
  const MapSegment({
    required this.minutes,
    this.service,
    this.fare,
    this.departure,
    this.bus = false,
  });

  final int minutes;
  final String? service;
  final String? fare;
  final String? departure;

  final bool bus;

  bool get walking => service == null;

  String get accessibleLabel => walking
      ? 'Walk $minutes minutes'
      : [
          service,
          departure,
          '$minutes minutes',
          fare,
        ].whereType<String>().join(', ');
}

class PlannerRouteMap extends StatelessWidget {
  const PlannerRouteMap({
    super.key,
    required this.overview,
    required this.segments,
    required this.origin,
    required this.destination,
    required this.mealMinutes,
    required this.mealAfterSegment,
    this.reference = true,
    this.selectedNumber = 2,
    this.alternativeNumber,
    this.onSelectMeal,
  });

  final bool overview;
  final List<MapSegment> segments;
  final String origin;
  final String destination;
  final int mealMinutes;
  final int mealAfterSegment;
  final bool reference;
  final int selectedNumber;
  final int? alternativeNumber;
  final ValueChanged<int>? onSelectMeal;

  bool get _matchesReference =>
      reference &&
      mealAfterSegment == 2 &&
      segments.length == 5 &&
      segments[0].walking &&
      !segments[1].walking &&
      segments[2].walking &&
      segments[3].walking &&
      !segments[4].walking;

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(16) / 16;
    final mapHeight = overview ? (_matchesReference ? 104.0 : 126.0) : 334.0;
    final pins =
        overview &&
        reference &&
        mealAfterSegment >= 0 &&
        mealAfterSegment < segments.length &&
        onSelectMeal != null;
    final currentPin = _matchesReference
        ? const Offset(179, 55)
        : _schematicStation(
            mealAfterSegment + 1,
            segments.length,
            mapHeight,
            true,
          );
    final nextPin = _matchesReference
        ? const Offset(247, 83)
        : const Offset(231, 104);
    final summary = [
      origin,
      for (final (index, segment) in segments.indexed) ...[
        segment.accessibleLabel,
        if (mealMinutes > 0 && index == mealAfterSegment)
          'Lunch $mealMinutes minutes',
      ],
      destination,
    ].join('. ');

    return AspectRatio(
      aspectRatio: 328 / mapHeight,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(15),
        child: LayoutBuilder(
          builder: (context, constraints) => Stack(
            children: [
              Positioned.fill(
                child: Semantics(
                  label: 'Route diagram. $summary',
                  image: true,
                  child: CustomPaint(
                    painter: _RoutePainter(
                      isOverview: overview,
                      isReference: _matchesReference,
                      studyBackdrop: reference,
                      segments: segments,
                      origin: origin,
                      destination: destination,
                      mealMinutes: mealMinutes,
                      mealAfterSegment: mealAfterSegment,
                      selectedNumber: selectedNumber,
                      alternativeNumber: alternativeNumber,
                      textScale: textScale.clamp(1.0, 1.12).toDouble(),
                    ),
                  ),
                ),
              ),
              if (pins)
                _pinButton(constraints, currentPin, mapHeight, selectedNumber),
              if (alternativeNumber case final number? when pins)
                _pinButton(constraints, nextPin, mapHeight, number),
            ],
          ),
        ),
      ),
    );
  }

  Widget _pinButton(
    BoxConstraints constraints,
    Offset point,
    double mapHeight,
    int number,
  ) {
    const target = 48.0;
    final left = point.dx / 328 * constraints.maxWidth - target / 2;
    final top = point.dy / mapHeight * constraints.maxHeight - target / 2;
    return Positioned(
      left: left
          .clamp(0.0, math.max(0.0, constraints.maxWidth - target))
          .toDouble(),
      top: top
          .clamp(0.0, math.max(0.0, constraints.maxHeight - target))
          .toDouble(),
      width: target,
      height: target,
      child: Semantics(
        label: 'Meal stop $number',
        button: true,
        selected: number == selectedNumber,
        onTap: () => onSelectMeal!(number),
        child: GestureDetector(
          excludeFromSemantics: true,
          behavior: HitTestBehavior.opaque,
          onTap: () => onSelectMeal!(number),
        ),
      ),
    );
  }
}

Offset _schematicStation(int index, int count, double height, bool overview) {
  const left = 25.0;
  const width = 278.0;
  final fraction = count > 0 ? index / count : 0.0;
  return overview
      ? Offset(left + width * fraction, height / 2 + (index.isEven ? 7 : -7))
      : Offset(
          left + width * (index.isEven ? .66 : .36),
          height - 55 - (height - 110) * fraction,
        );
}

class _RoutePainter extends CustomPainter {
  const _RoutePainter({
    required this.isOverview,
    required this.isReference,
    required this.studyBackdrop,
    required this.segments,
    required this.origin,
    required this.destination,
    required this.mealMinutes,
    required this.mealAfterSegment,
    required this.selectedNumber,
    required this.alternativeNumber,
    required this.textScale,
  });

  final bool isOverview;
  final bool isReference;
  final bool studyBackdrop;
  final List<MapSegment> segments;
  final String origin;
  final String destination;
  final int mealMinutes;
  final int mealAfterSegment;
  final int selectedNumber;
  final int? alternativeNumber;
  final double textScale;

  @override
  void paint(Canvas canvas, Size size) {
    final height = isOverview ? (isReference ? 104.0 : 126.0) : 334.0;
    canvas.save();
    canvas.scale(size.width / 328, size.height / height);
    _drawBackground(canvas, height, stylized: studyBackdrop);
    if (isReference && isOverview) {
      _drawOverview(canvas);
    } else if (isReference) {
      _drawPreview(canvas);
    } else {
      _drawAdaptive(canvas, height);
    }
    canvas.restore();
  }

  void _drawBackground(Canvas canvas, double height, {required bool stylized}) {
    canvas.drawRect(Rect.fromLTWH(0, 0, 328, height), Paint()..color = _land);
    if (stylized) {
      final shoreline = Path()
        ..moveTo(0, 0)
        ..lineTo(78, 0)
        ..lineTo(69, height * .15)
        ..lineTo(78, height * .29)
        ..lineTo(56, height * .49)
        ..lineTo(69, height * .68)
        ..lineTo(56, height * .85)
        ..lineTo(46, height)
        ..lineTo(0, height)
        ..close();
      canvas.drawPath(shoreline, Paint()..color = _water);
      for (final park in const [
        (.23, .38, .14, .17),
        (.74, .2, .18, .1),
        (.72, .73, .16, .08),
      ]) {
        final rect = Rect.fromLTWH(
          park.$1 * 328,
          park.$2 * height,
          park.$3 * 328,
          park.$4 * height,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(6)),
          Paint()..color = _park,
        );
      }
      for (final y in const [.10, .22, .36, .50, .64, .78, .91]) {
        _stroke(
          canvas,
          [Offset(62, y * height), Offset(328, (y - .035) * height)],
          Colors.white,
          1.7,
        );
      }
      for (final x in const [.29, .415, .54, .67, .8, .93]) {
        _stroke(
          canvas,
          [Offset((x - .042) * 328, height), Offset((x + .042) * 328, 0)],
          Colors.white,
          1.9,
        );
      }
    }
  }

  void _drawOverview(Canvas canvas) {
    const route = [
      [Offset(18, 56), Offset(44, 56), Offset(69, 56)],
      [Offset(69, 56), Offset(85, 52), Offset(113, 52), Offset(129, 51)],
      [Offset(129, 51), Offset(148, 48), Offset(165, 49), Offset(179, 55)],
      [Offset(179, 55), Offset(202, 58), Offset(217, 54), Offset(231, 53)],
      [Offset(231, 53), Offset(248, 47), Offset(277, 47), Offset(307, 46)],
    ];
    if (alternativeNumber != null) {
      _stroke(canvas, const [Offset(239, 50), Offset(247, 83)], _other, 1.4);
    }
    for (final (index, path) in route.indexed) {
      _routeStroke(canvas, path, segments[index]);
    }
    _endpoint(canvas, route.first.first, radius: 5);
    _endpoint(canvas, route.last.last, radius: 5);
    _number(canvas, route[2].last, selectedNumber, plannerTeal, radius: 10.5);
    if (alternativeNumber case final number?) {
      _number(canvas, const Offset(247, 83), number, _other, radius: 8.5);
    }
    _label(canvas, origin, const Offset(11, 78), 13, maxWidth: 72);
    _label(
      canvas,
      destination,
      const Offset(319, 67),
      13,
      align: TextAlign.right,
      maxWidth: 70,
    );
    for (final (index, positions) in const [
      (44.0, 10.0, 32.0, 51.0),
      (101.0, 77.0, 74.0, 58.0),
      (153.0, 10.0, 32.0, 44.0),
      (208.0, 77.0, 74.0, 62.0),
      (268.0, 10.0, 32.0, 42.0),
    ].indexed) {
      _label(
        canvas,
        '${segments[index].minutes} min',
        Offset(positions.$1, positions.$2),
        18,
        align: TextAlign.center,
        maxWidth: 57,
        maximumScale: 1.0,
      );
      _arrow(canvas, positions.$1, positions.$3, positions.$4);
    }
  }

  void _drawPreview(Canvas canvas) {
    const start = Offset(86, 305);
    const firstBoard = Offset(162, 270);
    const firstExit = Offset(184, 205);
    const meal = Offset(249, 181);
    const secondBoard = Offset(184, 102);
    const finish = Offset(88, 31);
    const route = [
      [start, Offset(125, 305), firstBoard],
      [firstBoard, Offset(162, 223), firstExit],
      [firstExit, Offset(220, 205), meal],
      [meal, Offset(249, 140), Offset(207, 140), secondBoard],
      [secondBoard, Offset(184, 62), Offset(159, 31), finish],
    ];
    for (final (index, path) in route.indexed) {
      _routeStroke(canvas, path, segments[index]);
    }
    for (final stop in [firstBoard, firstExit, secondBoard]) {
      _stop(canvas, stop);
    }
    _endpoint(canvas, start);
    _endpoint(canvas, finish);
    _label(canvas, destination, const Offset(10, 14), 17, maxWidth: 86);
    _label(canvas, origin, const Offset(10, 312), 17, maxWidth: 86);
    _busLabel(canvas, segments[4], 47);
    _busLabel(canvas, segments[1], 214);
    _label(
      canvas,
      'Walk ${segments[0].minutes} min',
      const Offset(157, 294),
      18,
      color: walkRoute,
      maxWidth: 152,
    );
    _label(
      canvas,
      'Walk ${segments[2].minutes} min',
      const Offset(211, 215),
      18,
      color: walkRoute,
      maxWidth: 110,
    );
    _label(
      canvas,
      'Walk ${segments[3].minutes} min',
      const Offset(211, 107),
      18,
      color: walkRoute,
      maxWidth: 110,
    );
    _stroke(canvas, const [Offset(257, 180), Offset(265, 173)], plannerTeal, 2);
    _label(
      canvas,
      'Lunch',
      const Offset(293, 146),
      18,
      color: plannerTeal,
      align: TextAlign.center,
      maxWidth: 67,
    );
    _label(
      canvas,
      '$mealMinutes min',
      const Offset(293, 166),
      18,
      color: plannerTeal,
      align: TextAlign.center,
      maxWidth: 67,
    );
    _meal(canvas, meal);
  }

  void _busLabel(Canvas canvas, MapSegment leg, double top) {
    final routeWidth = _label(
      canvas,
      leg.service!,
      Offset(12, top),
      21,
      maxWidth: 103,
    );
    if (leg.fare case final fare?) {
      _label(
        canvas,
        fare,
        Offset(19 + routeWidth, top + 3),
        17,
        color: plannerTeal,
        maxWidth: 33,
      );
    }
    final departureWidth = leg.departure == null
        ? 0.0
        : _label(
            canvas,
            leg.departure!,
            Offset(12, top + 25),
            20,
            maxWidth: 89,
          );
    _label(
      canvas,
      '${leg.minutes} min',
      Offset(12 + departureWidth + (departureWidth == 0 ? 0 : 6), top + 29),
      15,
      color: plannerMuted,
      maxWidth: 55,
    );
  }

  void _drawAdaptive(Canvas canvas, double height) {
    if (segments.isEmpty) return;
    final plot = Rect.fromLTWH(25, 36, 278, height - 72);
    final paths = _adaptivePaths(plot);
    for (final (index, path) in paths.indexed) {
      _routeStroke(canvas, path, segments[index]);
    }
    final available = paths.where((path) => path.isNotEmpty).toList();
    if (available.isEmpty) return;
    _endpoint(canvas, available.first.first);
    _endpoint(canvas, available.last.last);
    for (var i = 1; i < paths.length; i++) {
      if (paths[i].isNotEmpty &&
          segments[i].walking != segments[i - 1].walking) {
        _stop(canvas, paths[i].first);
      }
    }
    if (mealMinutes > 0 &&
        mealAfterSegment >= 0 &&
        mealAfterSegment < paths.length &&
        paths[mealAfterSegment].isNotEmpty) {
      final meal = paths[mealAfterSegment].last;
      if (isOverview && studyBackdrop) {
        _number(canvas, meal, selectedNumber, plannerTeal, radius: 9);
      } else {
        _meal(canvas, meal);
      }
    }
    if (isOverview && studyBackdrop) {
      _drawAdaptiveOverviewLabels(canvas, paths);
      _label(canvas, origin, const Offset(12, 112), 14, maxWidth: 130);
      _label(
        canvas,
        destination,
        const Offset(316, 112),
        14,
        align: TextAlign.right,
        maxWidth: 130,
      );
      return;
    }
    _label(canvas, origin, const Offset(12, 10), 14, maxWidth: 304);
    _label(
      canvas,
      destination,
      Offset(316, height - 24),
      14,
      align: TextAlign.right,
      maxWidth: 304,
    );
  }

  void _drawAdaptiveOverviewLabels(Canvas canvas, List<List<Offset>> paths) {
    for (final (index, path) in paths.indexed) {
      final center = Offset.lerp(path.first, path.last, .5)!;
      final above = index.isEven;
      _label(
        canvas,
        '${segments[index].minutes} min',
        Offset(center.dx, above ? 12 : 82),
        17,
        align: TextAlign.center,
        maxWidth: 57,
      );
      _arrow(canvas, center.dx, above ? 34 : 78, center.dy + (above ? -5 : 5));
    }
    if (alternativeNumber case final number?) {
      const pin = Offset(231, 104);
      _stroke(canvas, const [Offset(239, 70), pin], _other, 1.4);
      _number(canvas, pin, number, _other, radius: 8.5);
    }
  }

  List<List<Offset>> _adaptivePaths(Rect plot) {
    Offset station(int index) {
      final fraction = index / segments.length;
      return isOverview
          ? Offset(
              plot.left + plot.width * fraction,
              plot.center.dy + (index.isEven ? 7 : -7),
            )
          : Offset(
              plot.right - plot.width * (.24 + .50 * (index.isEven ? .2 : .8)),
              plot.bottom - plot.height * fraction,
            );
    }

    return [
      for (var i = 0; i < segments.length; i++) [station(i), station(i + 1)],
    ];
  }

  void _routeStroke(Canvas canvas, List<Offset> points, MapSegment segment) {
    final walking = segment.walking;
    if (points.length < 2) return;
    final path = _path(points);
    _paintLine(
      canvas,
      path,
      Colors.white,
      walking ? (isOverview ? 7 : 10) : (isOverview ? 10 : 14),
    );
    if (!walking) {
      _paintLine(
        canvas,
        path,
        segment.bus ? busRouteOutline : railRouteOutline,
        isOverview ? 7 : 10,
      );
      _paintLine(
        canvas,
        path,
        segment.bus ? busRoute : railRoute,
        isOverview ? 4.5 : 7,
      );
      return;
    }
    final dot = Paint()..color = walkRoute;
    for (final metric in path.computeMetrics()) {
      for (
        var offset = 1.0;
        offset < metric.length;
        offset += isOverview ? 6 : 7
      ) {
        final tangent = metric.getTangentForOffset(offset);
        if (tangent != null) {
          canvas.drawCircle(tangent.position, isOverview ? 1.9 : 2.5, dot);
        }
      }
    }
  }

  Path _path(List<Offset> points) {
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (final p in points.skip(1)) {
      path.lineTo(p.dx, p.dy);
    }
    return path;
  }

  void _stroke(Canvas canvas, List<Offset> points, Color color, double width) =>
      _paintLine(canvas, _path(points), color, width);

  void _paintLine(Canvas canvas, Path path, Color color, double width) {
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = width,
    );
  }

  void _circle(
    Canvas canvas,
    Offset center,
    double radius,
    Color fill, {
    Color outline = Colors.white,
    double edge = 1.6,
  }) {
    canvas.drawCircle(center, radius + edge / 2, Paint()..color = outline);
    canvas.drawCircle(center, radius - edge / 2, Paint()..color = fill);
  }

  void _endpoint(Canvas canvas, Offset center, {double radius = 6}) =>
      _circle(canvas, center, radius, plannerInk);

  void _stop(Canvas canvas, Offset point) {
    _circle(
      canvas,
      point,
      7,
      Colors.white,
      outline: busRouteOutline,
      edge: 2.8,
    );
    canvas.drawCircle(point, 3.3, Paint()..color = busRouteOutline);
  }

  void _number(
    Canvas canvas,
    Offset point,
    int number,
    Color fill, {
    required double radius,
  }) {
    _circle(canvas, point, radius, fill);
    final size = radius * 1.42;
    _label(
      canvas,
      '$number',
      point.translate(0, -size / 2 - 1),
      size,
      color: Colors.white,
      align: TextAlign.center,
      maximumScale: 1.0,
    );
  }

  void _arrow(Canvas canvas, double x, double start, double end) {
    final direction = end > start ? 1 : -1;
    _stroke(canvas, [Offset(x, start), Offset(x, end)], routeCallout, 1.55);
    _stroke(
      canvas,
      [
        Offset(x - 3.2, end - 4 * direction),
        Offset(x, end),
        Offset(x + 3.2, end - 4 * direction),
      ],
      routeCallout,
      1.55,
    );
  }

  void _meal(Canvas canvas, Offset point) {
    _circle(canvas, point, 12, plannerTeal, edge: 2);
    void utensil(List<Offset> points, [double width = 1.4]) => _stroke(
      canvas,
      points.map((offset) => point + offset).toList(),
      Colors.white,
      width,
    );
    for (final x in [-5.0, -2.5, 0.0]) {
      utensil([Offset(x, -6), Offset(x, -1.5)], 1);
    }
    utensil(const [Offset(-5, -1.5), Offset(-2.5, 1), Offset(0, -1.5)], 1);
    utensil(const [Offset(-2.5, 1), Offset(-2.5, 6)]);
    utensil(const [Offset(5, -6), Offset(3, -1), Offset(5, -1), Offset(5, 6)]);
  }

  double _label(
    Canvas canvas,
    String text,
    Offset anchor,
    double fontSize, {
    Color color = plannerInk,
    TextAlign align = TextAlign.left,
    double maxWidth = 328,
    double maximumScale = 1.12,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: fontSize * math.min(textScale, maximumScale),
          fontFamily: 'Roboto',
          fontWeight: FontWeight.w700,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: maxWidth);
    final adjustment = switch (align) {
      TextAlign.center => painter.width / 2,
      TextAlign.right => painter.width,
      _ => 0.0,
    };
    painter.paint(canvas, anchor.translate(-adjustment, -2));
    return painter.width;
  }

  @override
  bool shouldRepaint(covariant _RoutePainter oldDelegate) =>
      oldDelegate.isOverview != isOverview ||
      oldDelegate.isReference != isReference ||
      oldDelegate.segments != segments ||
      oldDelegate.origin != origin ||
      oldDelegate.destination != destination ||
      oldDelegate.mealMinutes != mealMinutes ||
      oldDelegate.mealAfterSegment != mealAfterSegment ||
      oldDelegate.selectedNumber != selectedNumber ||
      oldDelegate.alternativeNumber != alternativeNumber ||
      oldDelegate.textScale != textScale;
}
