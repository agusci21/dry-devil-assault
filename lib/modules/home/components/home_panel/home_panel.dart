import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_scroll_area.dart';
import 'package:dry_devil/modules/home/components/system_info_panel/cubit/system_info_cubit.dart';
import 'package:dry_devil/modules/home/components/system_info_panel/system_info_panel.dart';
import 'package:dry_devil/modules/software/components/software_requirements_panel/cubit/software_requirements_cubit.dart';
import 'package:dry_devil/modules/software/components/software_requirements_panel/software_requirements_panel.dart';
import 'package:dry_devil/modules/wifi_client/components/wifi_client_panel/cubit/wifi_client_cubit.dart';
import 'package:dry_devil/modules/wifi_client/components/wifi_client_panel/wifi_client_panel.dart';

/// Home dashboard: WiFi client, required software and the system snapshot.
///
/// The cards do not fit together on the 480x320 LCD, so the dashboard is a
/// `DdScrollArea` with permanent scroll controls.
final class HomePanel extends StatelessWidget {
  const HomePanel({
    super.key,
    this.systemInfoCubit,
    this.softwareCubit,
    this.wifiCubit,
  });

  final SystemInfoCubit? systemInfoCubit;
  final SoftwareRequirementsCubit? softwareCubit;
  final WifiClientCubit? wifiCubit;

  @override
  Widget build(BuildContext context) {
    return DdScrollArea(
      buttonSize: 40,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          WifiClientPanel(cubit: wifiCubit),
          const SizedBox(height: DdSpacing.sm),
          SoftwareRequirementsPanel(cubit: softwareCubit),
          const SizedBox(height: DdSpacing.sm),
          SystemInfoPanel(cubit: systemInfoCubit),
        ],
      ),
    );
  }
}
