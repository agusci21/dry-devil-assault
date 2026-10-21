import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/core/constants/app_constants.dart';
import 'package:dry_devil/core/entities/system_info.dart';
import 'package:dry_devil/core/formatters/format.dart';
import 'package:dry_devil/core/widgets/dd_info_row.dart';
import 'package:dry_devil/core/widgets/dd_panel.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_progress.dart';
import 'package:dry_devil/infrastructure/ioc_manager.dart';
import 'package:dry_devil/modules/home/components/system_info_panel/cubit/system_info_cubit.dart';
import 'package:dry_devil/modules/home/components/system_info_panel/cubit/system_info_state.dart';

/// Home panel: shows the current host (Raspberry Pi) information.
///
/// A "componente": a stateful widget whose state is driven by [SystemInfoCubit].
final class SystemInfoPanel extends StatefulWidget {
  const SystemInfoPanel({super.key, this.cubit});

  final SystemInfoCubit? cubit;

  @override
  State<SystemInfoPanel> createState() => _SystemInfoPanelState();
}

class _SystemInfoPanelState extends State<SystemInfoPanel> {
  late final SystemInfoCubit _cubit =
      widget.cubit ?? IoCManager.get<SystemInfoCubit>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _cubit.load();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<SystemInfoCubit, SystemInfoState>(
      bloc: _cubit,
      builder: (context, state) {
        return switch (state) {
          SystemInfoInitial() ||
          SystemInfoLoading() => const DdProgress(label: 'Leyendo sistema…'),
          SystemInfoFailed(:final error) => DdAlert(
            message: error.message,
            onRetry: _cubit.load,
          ),
          SystemInfoLoaded(:final info) => _SystemInfoView(info: info),
        };
      },
    );
  }
}

class _SystemInfoView extends StatelessWidget {
  const _SystemInfoView({required this.info});

  final SystemInfo info;

  @override
  Widget build(BuildContext context) {
    final used = info.memoryTotalBytes - info.memoryAvailableBytes;
    final memory =
        '${Format.bytes(used)} / ${Format.bytes(info.memoryTotalBytes)}'
        ' (${Format.percent(info.memoryUsedRatio ?? 0)})';
    final load =
        '${Format.load(info.loadAverage1m)} / '
        '${Format.load(info.loadAverage5m)} / '
        '${Format.load(info.loadAverage15m)}';

    return LayoutBuilder(
      builder: (context, constraints) {
        // No scroll is allowed, so on short kiosk screens (480x320) the panel
        // scales down just enough to keep every metric visible.
        return FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: constraints.maxWidth,
            child: DdPanel(
              title: info.hostname.isEmpty
                  ? AppConstants.appName
                  : info.hostname,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DdInfoRow(label: 'Sistema operativo', value: info.osName),
                  DdInfoRow(label: 'Kernel', value: info.kernelVersion),
                  DdInfoRow(label: 'CPU', value: info.cpuModel),
                  DdInfoRow(
                    label: 'Uptime',
                    value: Format.uptime(info.uptimeSeconds),
                  ),
                  DdInfoRow(label: 'Carga (1/5/15m)', value: load),
                  DdInfoRow(label: 'Memoria', value: memory),
                  DdInfoRow(
                    label: 'Temperatura',
                    value: Format.temperature(info.temperatureCelsius),
                  ),
                  DdInfoRow(
                    label: 'Direcciones IP',
                    value: Format.ipList(info.ipAddresses),
                    mono: true,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
