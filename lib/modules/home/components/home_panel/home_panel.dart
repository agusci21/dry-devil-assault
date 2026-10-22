import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_scroll_area.dart';
import 'package:dry_devil/modules/home/components/system_info_panel/cubit/system_info_cubit.dart';
import 'package:dry_devil/modules/home/components/system_info_panel/system_info_panel.dart';
import 'package:dry_devil/modules/software/components/software_requirements_panel/cubit/software_requirements_cubit.dart';
import 'package:dry_devil/modules/software/components/software_requirements_panel/software_requirements_panel.dart';

/// Home dashboard: required software plus the current system snapshot.
///
/// The two cards do not fit together on the 480x320 LCD, so the dashboard is a
/// `DdScrollArea` with permanent scroll controls.
final class HomePanel extends StatelessWidget {
  const HomePanel({super.key, this.systemInfoCubit, this.softwareCubit});

  final SystemInfoCubit? systemInfoCubit;
  final SoftwareRequirementsCubit? softwareCubit;

  @override
  Widget build(BuildContext context) {
    return DdScrollArea(
      buttonSize: 40,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SoftwareRequirementsPanel(cubit: softwareCubit),
          const SizedBox(height: DdSpacing.sm),
          SystemInfoPanel(cubit: systemInfoCubit),
        ],
      ),
    );
  }
}
