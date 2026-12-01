import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'app/theme.dart';
import 'features/planner/trip_home.dart';

void main() => runApp(const HumanApp());

class HumanApp extends StatelessWidget {
  const HumanApp({super.key});

  bool get _mobileWeb =>
      kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Eat Mode',
    debugShowCheckedModeBanner: false,
    theme: eatModeTheme(),
    scrollBehavior: _mobileWeb
        ? const MaterialScrollBehavior().copyWith(
            overscroll: false,
            physics: const ClampingScrollPhysics(
              parent: RangeMaintainingScrollPhysics(),
            ),
          )
        : null,
    home: const TripHome(),
  );
}
