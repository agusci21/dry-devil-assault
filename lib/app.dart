import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/constants/app_constants.dart';
import 'package:dry_devil/modules/shell/components/app_shell/app_shell.dart';

/// Root application widget.
final class DryDevilApp extends StatelessWidget {
  const DryDevilApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConstants.appName,
      theme: AppTheme.dark(),
      debugShowCheckedModeBanner: false,
      home: const AppShell(),
    );
  }
}
