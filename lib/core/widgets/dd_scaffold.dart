import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';

/// Fullscreen root scaffold of the app.
final class DdScaffold extends StatelessWidget {
  const DdScaffold({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(child: child),
    );
  }
}
