import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_info_row.dart';
import 'package:dry_devil/core/widgets/dd_panel.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_cubit.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_state.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/widgets/option_card.dart';
import 'package:dry_devil/modules/hashcat/domain/hashcat_mode_detector.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_device.dart';

/// Step 5: compute device selection.
final class DeviceStep extends StatelessWidget {
  const DeviceStep({super.key, required this.state, required this.cubit});

  final HashcatState state;
  final HashcatCubit cubit;

  @override
  Widget build(BuildContext context) {
    return DdPanel(
      title: 'Dispositivo',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DdText(
            'Elegí el dispositivo que ejecutará hashcat.',
            variant: DdTextVariant.body,
            color: AppColors.textSecondary,
          ),
          const SizedBox(height: DdSpacing.sm),
          DdText(
            'En Raspberry Pi normalmente solo hay CPU. Si hay una GPU '
            'disponible se ofrece automáticamente. La selección es explícita: '
            'tocá el dispositivo que quieras usar.',
            variant: DdTextVariant.caption,
            color: AppColors.textSecondary,
          ),
          const SizedBox(height: DdSpacing.sm),
          _modeRow(),
          const SizedBox(height: DdSpacing.sm),
          if (state.devicesLoading)
            DdText(
              'Detectando dispositivos…',
              variant: DdTextVariant.caption,
              color: AppColors.textSecondary,
            )
          else ...[
            if (state.devicesError != null)
              DdAlert(message: state.devicesError!.message, onRetry: cubit.load)
            else if (state.devices.isEmpty)
              DdAlert(
                message:
                    'hashcat no detectó dispositivos. Verificá que hashcat y '
                    'el driver OpenCL estén instalados y reintentá la '
                    'detección.',
                onRetry: cubit.load,
              )
            else
              for (var index = 0; index < state.devices.length; index++) ...[
                if (index > 0) const SizedBox(height: DdSpacing.sm),
                _deviceCard(state.devices[index], index),
              ],
          ],
        ],
      ),
    );
  }

  Widget _modeRow() {
    final mode = _hashMode;
    return DdInfoRow(
      label: 'Modo hash',
      value: mode == null
          ? 'Seleccioná una captura para detectarlo'
          : '$mode · WPA/PMKID (familia 22000)',
      mono: mode != null,
    );
  }

  int? get _hashMode {
    final path = state.selectedHash?.hashPath;
    if (path == null || path.trim().isEmpty) return null;
    return HashcatModeDetector.detect(path, forced: state.hashModeOverride);
  }

  Widget _deviceCard(HashcatDevice device, int index) {
    final selected = index == state.selectedDeviceIndex;
    final flag = device.backendFlag;

    return HashcatOptionCard(
      key: ValueKey<String>('device-$index'),
      selected: selected,
      onTap: () => cubit.selectDevice(index),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          DdText(
            device.name.trim().isEmpty ? device.label : device.name,
            variant: DdTextVariant.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: DdSpacing.xs),
          DdText(
            'Tipo: ${device.type.label} · Backend: ${device.backendName}',
            variant: DdTextVariant.caption,
            color: AppColors.textSecondary,
          ),
          DdText(
            flag == null ? 'Backend sin flag -D' : 'Backend -D $flag',
            variant: DdTextVariant.caption,
            color: AppColors.textSecondary,
          ),
          if (device.memoryMb != null)
            DdText(
              'Memoria: ${device.memoryMb} MB',
              variant: DdTextVariant.caption,
              color: AppColors.textSecondary,
            ),
          DdText(
            selected ? 'Seleccionado' : 'Tocá para usar este dispositivo',
            variant: DdTextVariant.caption,
            color: selected ? AppColors.primary : AppColors.info,
          ),
        ],
      ),
    );
  }
}
