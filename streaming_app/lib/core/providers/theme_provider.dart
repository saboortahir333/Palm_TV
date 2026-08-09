import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

// The ThemeMode can be system, light, or dark.
final themeProvider = StateNotifierProvider<ThemeNotifier, ThemeMode>((ref) {
  return ThemeNotifier();
});

class ThemeNotifier extends StateNotifier<ThemeMode> {
  ThemeNotifier() : super(ThemeMode.system) {
    _loadTheme();
  }

  // We could use StorageService or SharedPreferences to persist theme.
  // For now we just default to system.
  Future<void> _loadTheme() async {
    // If you add shared_preferences later, you can load the saved preference here.
    // e.g. final isDark = prefs.getBool('isDark');
  }

  void setThemeMode(ThemeMode mode) {
    state = mode;
    // Save to preferences here
  }
}
