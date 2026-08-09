import 'package:palm_tv/core/constants/theme_extension.dart';
import 'package:flutter/material.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_strings.dart';

class NoContentPlaceholder extends StatelessWidget {
  final String? message;
  final IconData icon;
  final VoidCallback? onRetry;

  const NoContentPlaceholder({
    super.key,
    this.message,
    this.icon = Icons.folder_open,
    this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 64, color: context.textTertiary),
          SizedBox(height: 16),
          Text(
            message ?? AppStrings.noContentAvailable,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: context.textSecondary,
              fontSize: 14,
            ),
          ),
          if (onRetry != null) ...[
            SizedBox(height: 24),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.accentRed,
                padding: EdgeInsets.symmetric(
                  horizontal: 32,
                  vertical: 12,
                ),
              ),
              onPressed: onRetry,
              child: Text(AppStrings.tryAgain),
            ),
          ],
        ],
      ),
    );
  }
}
