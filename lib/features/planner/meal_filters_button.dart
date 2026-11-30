import 'package:flutter/material.dart';

import '../../app/theme.dart';

class MealFiltersButton extends StatelessWidget {
  const MealFiltersButton({
    super.key,
    required this.onPressed,
    this.label = 'Filters',
  });

  final VoidCallback? onPressed;
  final String label;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: onPressed,
    icon: const Icon(Icons.tune_rounded, size: 28),
    label: Text(label),
    style: OutlinedButton.styleFrom(
      backgroundColor: Colors.white,
      foregroundColor: teal,
      minimumSize: const Size(0, 54),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      side: const BorderSide(color: teal, width: 1.2),
      textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
    ),
  );
}
