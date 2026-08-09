import 'package:flutter/material.dart';

class AppColors {
  // Primary background colors (Deep slate / navy for less eye strain)
  static const Color primaryBg = Color(0xFF0F172A); // Slate 900
  static const Color secondaryBg = Color(0xFF1E293B); // Slate 800
  static const Color tertiaryBg = Color(0xFF334155); // Slate 700

  // Accent colors (Unique, calming but vibrant)
  static const Color primaryAccent = Color(0xFF8B5CF6); // Vibrant Violet
  static const Color secondaryAccent = Color(0xFF14B8A6); // Calming Teal
  
  // Backwards compatibility for existing red references (mapped to primaryAccent or soft coral)
  static const Color accentRed = Color(0xFFF43F5E); // Rose 500 (softer red)
  static const Color accentGreen = Color(0xFF10B981);
  static const Color accentBlue = Color(0xFF3B82F6);

  // Text colors (Off-white for better readability)
  static const Color textPrimary = Color(0xFFF8FAFC); // Slate 50
  static const Color textSecondary = Color(0xFF94A3B8); // Slate 400
  static const Color textTertiary = Color(0xFF64748B); // Slate 500
  static const Color textHint = Color(0xFF475569); // Slate 600

  // Status colors
  static const Color errorRed = Color(0xFFEF4444);
  static const Color successGreen = Color(0xFF22C55E);
  static const Color warningOrange = Color(0xFFF59E0B);
  static const Color infoBlue = Color(0xFF3B82F6);

  // Border & divider
  static const Color borderDark = Color(0xFF334155);
  static const Color dividerColor = Color(0xFF1E293B);

  // Overlay for glassmorphism
  static const Color overlayDark = Color(0x990F172A);
  static const Color overlayLight = Color(0x1AFFFFFF);

  // Buttons
  static const Color buttonPrimaryBg = Color(0xFF8B5CF6);
  static const Color buttonSecondaryBg = Color(0xFF1E293B);

  // ── Light Theme Colors ─────────────────────────────────────────────────────
  static const Color lightPrimaryBg = Color(0xFFF8FAFC); // Slate 50
  static const Color lightSecondaryBg = Color(0xFFFFFFFF); // White
  static const Color lightTertiaryBg = Color(0xFFF1F5F9); // Slate 100
  static const Color lightTextPrimary = Color(0xFF0F172A); // Slate 900
  static const Color lightTextSecondary = Color(0xFF475569); // Slate 600
  static const Color lightTextTertiary = Color(0xFF64748B); // Slate 500
  static const Color lightBorder = Color(0xFFE2E8F0); // Slate 200

  // ── ThemeData Generators ───────────────────────────────────────────────────

  static ThemeData get darkTheme {
    return ThemeData.dark().copyWith(
      scaffoldBackgroundColor: primaryBg,
      primaryColor: primaryAccent,
      colorScheme: const ColorScheme.dark(
        primary: primaryAccent,
        secondary: secondaryAccent,
        surface: secondaryBg,
        error: errorRed,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: primaryBg,
        elevation: 0,
        centerTitle: false,
        iconTheme: IconThemeData(color: Colors.white),
        titleTextStyle: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: primaryBg,
        selectedItemColor: primaryAccent,
        unselectedItemColor: textTertiary,
      ),
      textTheme: const TextTheme(
        bodyLarge: TextStyle(color: textPrimary),
        bodyMedium: TextStyle(color: textPrimary),
        bodySmall: TextStyle(color: textSecondary),
      ),
    );
  }

  static ThemeData get lightTheme {
    return ThemeData.light().copyWith(
      scaffoldBackgroundColor: lightPrimaryBg,
      primaryColor: primaryAccent,
      colorScheme: const ColorScheme.light(
        primary: primaryAccent,
        secondary: secondaryAccent,
        surface: lightSecondaryBg,
        error: errorRed,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: lightPrimaryBg,
        elevation: 0,
        centerTitle: false,
        iconTheme: IconThemeData(color: lightTextPrimary),
        titleTextStyle: TextStyle(color: lightTextPrimary, fontSize: 20, fontWeight: FontWeight.bold),
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: lightPrimaryBg,
        selectedItemColor: primaryAccent,
        unselectedItemColor: lightTextTertiary,
      ),
      textTheme: const TextTheme(
        bodyLarge: TextStyle(color: lightTextPrimary),
        bodyMedium: TextStyle(color: lightTextPrimary),
        bodySmall: TextStyle(color: lightTextSecondary),
      ),
    );
  }
}
