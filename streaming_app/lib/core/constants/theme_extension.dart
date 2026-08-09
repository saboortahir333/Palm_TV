import 'package:flutter/material.dart';
import 'app_colors.dart';

extension ThemeColors on BuildContext {
  bool get isLight => Theme.of(this).brightness == Brightness.light;

  Color get primaryBg => isLight ? AppColors.lightPrimaryBg : AppColors.primaryBg;
  Color get secondaryBg => isLight ? AppColors.lightSecondaryBg : AppColors.secondaryBg;
  Color get tertiaryBg => isLight ? AppColors.lightTertiaryBg : AppColors.tertiaryBg;
  
  Color get textPrimary => isLight ? AppColors.lightTextPrimary : AppColors.textPrimary;
  Color get textSecondary => isLight ? AppColors.lightTextSecondary : AppColors.textSecondary;
  Color get textTertiary => isLight ? AppColors.lightTextTertiary : AppColors.textTertiary;
  
  Color get borderDark => isLight ? AppColors.lightBorder : AppColors.borderDark;
  Color get dividerColor => isLight ? AppColors.lightBorder : AppColors.dividerColor;
  
  Color get overlayDark => isLight ? Colors.black12 : AppColors.overlayDark;
  Color get overlayLight => isLight ? Colors.black12 : AppColors.overlayLight;
}
