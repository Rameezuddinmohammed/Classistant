import 'package:flutter/material.dart';

class AppColors {
  // Light Mode
  static const backgroundPrimaryLight = Color(0xFFF5F5F5);
  static const backgroundSecondaryLight = Color(0xFFFFFFFF);
  static const backgroundTertiaryLight = Color(0xFFE8E8E8);
  static const textPrimaryLight = Color(0xFF1A1A1A);
  static const textSecondaryLight = Color(0xFF5C5C5C);
  static const textTertiaryLight = Color(0xFF8A8A8A);
  static const borderSubtleLight = Color(0xFFE0E0E0);

  // Dark Mode (Soft Dark)
  static const backgroundPrimaryDark = Color(0xFF1C1C1C);
  static const backgroundSecondaryDark = Color(0xFF2D2D2D);
  static const backgroundTertiaryDark = Color(0xFF383838);
  static const textPrimaryDark = Color(0xFFFFFFFF);
  static const textSecondaryDark = Color(0xFFB3B3B3);
  static const textTertiaryDark = Color(0xFF6B6B6B);
  static const borderSubtleDark = Color(0xFF404040);

  // Accent Colors
  static const accentPrimary = Color(0xFF0078D4);
  static const accentSecondary = Color(0xFF005A9E);
  static const accentPrimaryDark = Color(0xFF60CDFF);
  static const accentSecondaryDark = Color(0xFF0078D4);

  // Semantic Colors - Light
  static const success = Color(0xFF107C10);
  static const warning = Color(0xFFCA5010);
  static const danger = Color(0xFFD13438);
  static const info = Color(0xFF0078D4);

  // Semantic Colors - Dark
  static const successDark = Color(0xFF6CCB5F);
  static const warningDark = Color(0xFFFCB900);
  static const dangerDark = Color(0xFFFF6B6B);
  static const infoDark = Color(0xFF60CDFF);

  // Attendance Risk Colors
  static Color getAttendanceColor(double percentage, {bool isDark = false}) {
    if (percentage >= 75) {
      return isDark ? successDark : success;
    } else if (percentage >= 65) {
      return isDark ? warningDark : warning;
    } else {
      return isDark ? dangerDark : danger;
    }
  }
}
