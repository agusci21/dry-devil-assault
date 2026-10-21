import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/application/theme/app_theme.dart';

void main() {
  test('dark theme exposes the expected colors', () {
    final theme = AppTheme.dark();
    expect(theme.brightness, Brightness.dark);
    expect(theme.scaffoldBackgroundColor, AppColors.background);
    expect(theme.colorScheme.primary, AppColors.primary);
    expect(theme.colorScheme.onPrimary, AppColors.onPrimary);
    expect(theme.colorScheme.error, AppColors.danger);
  });

  test('palette constants have the expected values', () {
    expect(AppColors.background, const Color(0xFF0B0E14));
    expect(AppColors.surface, const Color(0xFF141A24));
    expect(AppColors.textPrimary, const Color(0xFFE6EDF3));
    expect(AppColors.primary, const Color(0xFF3DDC97));
  });
}
