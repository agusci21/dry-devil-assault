import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';

/// Thin horizontal separator.
final class DdDivider extends StatelessWidget {
  const DdDivider({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(height: 1, color: AppColors.border);
  }
}
