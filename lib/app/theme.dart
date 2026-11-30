import 'package:flutter/material.dart';

const ink = Color(0xff152d31);
const teal = Color(0xff075a50);
const mint = Color(0xffe8f4f0);
const surface = Color(0xfff2f6f4);

ThemeData eatModeTheme() {
  final colors = ColorScheme.fromSeed(
    seedColor: teal,
    surface: surface,
    primary: teal,
    onSurface: ink,
  );
  final base = ThemeData(
    colorScheme: colors,
    scaffoldBackgroundColor: surface,
    fontFamily: 'Roboto',
  );
  final largeButton = ButtonStyle(
    minimumSize: const WidgetStatePropertyAll(Size(0, 52)),
    textStyle: const WidgetStatePropertyAll(
      TextStyle(
        fontFamily: 'Roboto',
        fontSize: 17,
        fontWeight: FontWeight.w700,
      ),
    ),
    shape: WidgetStatePropertyAll(
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
  );
  return base.copyWith(
    appBarTheme: const AppBarTheme(
      backgroundColor: surface,
      foregroundColor: ink,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: TextStyle(
        color: ink,
        fontFamily: 'Roboto',
        fontSize: 23,
        fontWeight: FontWeight.w800,
      ),
    ),
    textTheme: base.textTheme
        .copyWith(
          headlineMedium: const TextStyle(
            fontSize: 30,
            fontWeight: FontWeight.w800,
            color: ink,
          ),
          titleLarge: const TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w800,
            color: ink,
          ),
          titleMedium: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: ink,
          ),
          bodyLarge: const TextStyle(fontSize: 18, height: 1.32, color: ink),
          bodyMedium: const TextStyle(fontSize: 16, height: 1.35, color: ink),
        )
        .apply(fontFamily: 'Roboto'),
    filledButtonTheme: FilledButtonThemeData(style: largeButton),
    outlinedButtonTheme: OutlinedButtonThemeData(style: largeButton),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)),
    ),
  );
}
