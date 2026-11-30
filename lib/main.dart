import 'package:flutter/material.dart';

import 'app/theme.dart';
import 'features/planner/trip_home.dart';

void main() => runApp(const HumanApp());

class HumanApp extends StatelessWidget {
  const HumanApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Eat Mode',
    debugShowCheckedModeBanner: false,
    theme: eatModeTheme(),
    home: const TripHome(),
  );
}
