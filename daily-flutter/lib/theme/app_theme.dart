import 'package:flutter/material.dart';

/// Farbpalette 1:1 aus dem Swift-Prototyp (Theme.swift) übernommen.
/// Nur Platzhalter — das eigentliche Design kommt später aus Figma.
class AppColors {
  static const bg = Color(0xFF000000);
  static const bgElev = Color(0xFF1C1C1E);
  static const bgElev2 = Color(0xFF2C2C2E);
  static const accent = Color(0xFFFF9F0A);
  static const accentSoft = Color(0x29FF9F0A);
  static const redA = Color(0xFFFF453A);
  static const text2 = Color(0x99EBEBF5);
  static const text3 = Color(0x4DEBEBF5);

  static const dotFocus = Color(0xFFFF9F0A);
  static const dotSport = Color(0xFF30D158);
  static const dotChill = Color(0xFF64D2FF);
  static const dotSchool = Color(0xFFBF5AF2);
  static const dotTodo = Color(0xFFFF453A);
  static const dotMeal = Color(0xFFFFD60A);
}

enum EventCategory { focus, sport, chill, school, todo, meal }

extension CategoryX on EventCategory {
  Color get color {
    switch (this) {
      case EventCategory.focus:
        return AppColors.dotFocus;
      case EventCategory.sport:
        return AppColors.dotSport;
      case EventCategory.chill:
        return AppColors.dotChill;
      case EventCategory.school:
        return AppColors.dotSchool;
      case EventCategory.todo:
        return AppColors.dotTodo;
      case EventCategory.meal:
        return AppColors.dotMeal;
    }
  }

  String get label {
    switch (this) {
      case EventCategory.focus:
        return 'Fokus';
      case EventCategory.sport:
        return 'Sport';
      case EventCategory.chill:
        return 'Chill';
      case EventCategory.school:
        return 'Schule';
      case EventCategory.todo:
        return 'To-Do';
      case EventCategory.meal:
        return 'Essen';
    }
  }
}

ThemeData buildAppTheme() {
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: AppColors.bg,
    colorScheme: const ColorScheme.dark(
      surface: AppColors.bgElev,
      primary: AppColors.accent,
      secondary: AppColors.accent,
      error: AppColors.redA,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.bg,
      foregroundColor: Colors.white,
      elevation: 0,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: AppColors.bgElev,
      indicatorColor: AppColors.accentSoft,
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return IconThemeData(color: selected ? AppColors.accent : AppColors.text2);
      }),
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return TextStyle(
          color: selected ? AppColors.accent : AppColors.text2,
          fontSize: 12,
        );
      }),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: AppColors.accent,
      foregroundColor: Colors.black,
    ),
    cardTheme: const CardThemeData(
      color: AppColors.bgElev,
      elevation: 0,
    ),
    dividerColor: AppColors.text3,
  );
}
