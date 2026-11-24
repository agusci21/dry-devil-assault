import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_expansion_panel.dart';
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
            'En equipos de bajos recursos normalmente solo hay CPU. Si hay una GPU '
            'disponible se ofrece automáticamente. La selección es explícita: '
            'tocá el dispositivo que quieras usar.',
            variant: DdTextVariant.caption,
            color: AppColors.textSecondary,
          ),
          const SizedBox(height: DdSpacing.sm),
          _modeRow(),
          const SizedBox(height: DdSpacing.sm),
          if (state.devicesLoading && state.devices.isEmpty)
            DdText(
              'Detectando dispositivos…',
              variant: DdTextVariant.caption,
              color: AppColors.textSecondary,
            )
          else ...[
            if (state.devicesError != null)
              DdAlert(
                message: state.devicesError!.message,
                onRetry: cubit.refreshDevices,
              )
            else if (state.devices.isEmpty)
              DdAlert(
                message:
                    'hashcat no ve dispositivos OpenCL. Sin un ICD cargado no '
                    'puede usar la CPU ni la GPU; instalá el driver y '
                    'reintentá la detección.',
                onRetry: cubit.refreshDevices,
              ),
            if (state.devices.isEmpty) ...[
              const SizedBox(height: DdSpacing.sm),
              _deviceHelp(),
            ] else ...[
              _deviceSummary(),
              const SizedBox(height: DdSpacing.sm),
              for (var index = 0; index < state.devices.length; index++) ...[
                if (index > 0) const SizedBox(height: DdSpacing.sm),
                _deviceCard(state.devices[index], index),
              ],
              const SizedBox(height: DdSpacing.sm),
              DdButton(
                label: 'Reintentar detección',
                onPressed: state.devicesLoading ? null : cubit.refreshDevices,
                dense: true,
              ),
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

  /// Contador y aviso de GPU para que el operador confirme la detección.
  Widget _deviceSummary() {
    final count = state.devices.length;
    final hasGpu = state.devices.any(
      (device) => device.type == HashcatDeviceType.gpu,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        DdText(
          '$count dispositivo${count == 1 ? '' : 's'}',
          variant: DdTextVariant.label,
        ),
        if (hasGpu)
          DdText(
            'GPU disponible',
            variant: DdTextVariant.caption,
            color: AppColors.primary,
          ),
      ],
    );
  }

  /// Ayuda accionable cuando no hay ningún dispositivo OpenCL.
  Widget _deviceHelp() {
    return DdExpansionPanel(
      title: 'Cómo habilitar la GPU/CPU',
      initiallyExpanded: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: const [
          DdText(
            'AMD (Rusticl): sudo apt install mesa-opencl-icd clinfo',
            variant: DdTextVariant.mono,
          ),
          DdText(
            'o el runtime ROCm: sudo apt install rocm-opencl-runtime',
            variant: DdTextVariant.mono,
          ),
          SizedBox(height: DdSpacing.xs),
          DdText(
            'NVIDIA: instalá el driver propietario (incluye su ICD OpenCL).',
            variant: DdTextVariant.caption,
          ),
          DdText(
            'Intel: sudo apt install intel-opencl-icd',
            variant: DdTextVariant.mono,
          ),
          DdText(
            'Linux sin OpenCL: sudo apt install pocl-opencl-icd',
            variant: DdTextVariant.mono,
          ),
          SizedBox(height: DdSpacing.xs),
          DdText(
            'Verificá con: clinfo -l (debe listar dispositivos) y luego '
            'hashcat -I (debe mostrar Backend Device ID).',
            variant: DdTextVariant.caption,
            color: AppColors.textSecondary,
          ),
        ],
      ),
    );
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
