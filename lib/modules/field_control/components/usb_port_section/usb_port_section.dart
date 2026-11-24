import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_panel.dart';
import 'package:dry_devil/core/widgets/dd_progress.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/infrastructure/ioc_manager.dart';
import 'package:dry_devil/modules/field_control/components/field_control_section/cubit/field_control_cubit.dart';
import 'package:dry_devil/modules/field_control/components/field_control_section/cubit/field_control_state.dart';
import 'package:dry_devil/modules/field_control/entities/field_service.dart';

/// Apartado “Puerto único USB” de Ajustes.
///
/// En la Raspberry Pi Zero / Zero 2 W el único puerto USB de datos puede
/// funcionar como *gadget* (la Pi se conecta a una PC o celular) o como *host*
/// (se conectan teclado, mouse, etc.). La lectura y el cambio se delegan al
/// [FieldControlCubit]; el widget nunca habla con un servicio directamente.
/// El panel de Ajustes ya aporta el área de scroll, así que la sección es un
/// [Column] simple.
final class UsbPortSection extends StatefulWidget {
  const UsbPortSection({super.key, this.cubit});

  final FieldControlCubit? cubit;

  @override
  State<UsbPortSection> createState() => _UsbPortSectionState();
}

class _UsbPortSectionState extends State<UsbPortSection> {
  late final bool _ownsCubit = widget.cubit == null;
  late final FieldControlCubit _cubit =
      widget.cubit ?? IoCManager.get<FieldControlCubit>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _cubit.load();
    });
  }

  @override
  void dispose() {
    if (_ownsCubit) _cubit.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<FieldControlCubit, FieldControlState>(
      bloc: _cubit,
      builder: (context, state) {
        final dataPort = state.statusOf(FieldService.dataPort);

        return DdPanel(
          title: 'Puerto único USB',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (state.isLoading && dataPort == null)
                const DdProgress(label: 'Leyendo puerto USB…')
              else if (dataPort == null)
                DdAlert(
                  message: 'No se pudo leer el estado del puerto USB.',
                  onRetry: _cubit.load,
                )
              else if (!dataPort.installed)
                const DdText(
                  'El script dry-devil-data-port no está instalado. '
                  'Actualizá el paquete .deb.',
                )
              else if (!dataPort.supported)
                const DdText(
                  'Este equipo no tiene un único puerto de datos. '
                  'La selección gadget/host solo aplica a Raspberry Pi '
                  'Zero / Zero 2 W.',
                )
              else ...[
                const DdText('Elegí cómo usar el único puerto USB de datos:'),
                const SizedBox(height: DdSpacing.xs),
                const DdText(
                  'Gadget: conecta el equipo a una PC o celular por USB '
                  '(Ethernet gadget).',
                  variant: DdTextVariant.caption,
                ),
                const DdText(
                  'Host: permite conectar teclado, mouse u otros '
                  'dispositivos USB.',
                  variant: DdTextVariant.caption,
                ),
                const SizedBox(height: DdSpacing.sm),
                DdText(
                  'Modo configurado: ${_modeLabel(dataPort.mode)}',
                  variant: DdTextVariant.label,
                ),
                const SizedBox(height: DdSpacing.sm),
                Row(
                  children: [
                    Expanded(
                      child: DdButton(
                        key: const ValueKey<String>('usb-port-gadget'),
                        label: 'Gadget (PC/celular)',
                        icon: Icons.usb,
                        dense: true,
                        selected: dataPort.mode == 'gadget',
                        onPressed: _disabled
                            ? null
                            : () => _selectDataPort(context, 'gadget'),
                      ),
                    ),
                    const SizedBox(width: DdSpacing.sm),
                    Expanded(
                      child: DdButton(
                        key: const ValueKey<String>('usb-port-host'),
                        label: 'Host (teclado/mouse)',
                        icon: Icons.keyboard,
                        dense: true,
                        selected: dataPort.mode == 'host',
                        onPressed: _disabled
                            ? null
                            : () => _selectDataPort(context, 'host'),
                      ),
                    ),
                  ],
                ),
                if (state.isBusy) ...[
                  const SizedBox(height: DdSpacing.sm),
                  const DdProgress(label: 'Aplicando…'),
                ],
                if (dataPort.rebootRequired) ...[
                  const SizedBox(height: DdSpacing.sm),
                  const DdAlert(
                    message: 'El cambio se aplica al reiniciar el equipo.',
                  ),
                  const SizedBox(height: DdSpacing.sm),
                  DdButton(
                    key: const ValueKey<String>('usb-port-reboot'),
                    label: 'Reiniciar para aplicar',
                    icon: Icons.restart_alt,
                    dense: true,
                    onPressed: _disabled ? null : () => _confirmReboot(context),
                  ),
                ],
                if (state.error != null) ...[
                  const SizedBox(height: DdSpacing.sm),
                  DdAlert(message: state.error!.message, onRetry: _cubit.load),
                ],
              ],
            ],
          ),
        );
      },
    );
  }

  /// Bloquea las acciones mientras se lee o se aplica un cambio.
  bool get _disabled => _cubit.state.isBusy || _cubit.state.isLoading;

  /// Etiqueta legible del modo reportado por `dry-devil-data-port`.
  String _modeLabel(String mode) {
    return switch (mode) {
      'gadget' => 'Gadget (PC/celular)',
      'host' => 'Host (teclado/mouse)',
      'otg' => 'OTG',
      _ => 'Desconocido',
    };
  }

  /// Cambia el puerto de datos y, si el cambio requiere reiniciar, ofrece
  /// reiniciar inmediatamente.
  Future<void> _selectDataPort(BuildContext context, String mode) async {
    if (mode != 'gadget' && mode != 'host') return;
    if (_cubit.state.statusOf(FieldService.dataPort)?.mode == mode) return;

    await _cubit.setDataPort(mode);
    if (!mounted || !context.mounted) return;

    final updated = _cubit.state.statusOf(FieldService.dataPort);
    if (updated?.rebootRequired == true) {
      await _confirmReboot(context);
    }
  }

  /// Confirma el reinicio de la Pi para aplicar el cambio de puerto.
  Future<void> _confirmReboot(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const DdText('Reiniciar el equipo'),
        content: const DdText(
          'El cambio se aplica al reiniciar. El equipo se reiniciará.',
        ),
        actions: [
          SizedBox(
            width: 140,
            child: DdButton(
              key: const ValueKey<String>('usb-port-reboot-cancel'),
              label: 'Cancelar',
              dense: true,
              onPressed: () => Navigator.of(dialogContext).pop(false),
            ),
          ),
          SizedBox(
            width: 140,
            child: DdButton(
              key: const ValueKey<String>('usb-port-reboot-confirm'),
              label: 'Reiniciar',
              dense: true,
              danger: true,
              onPressed: () => Navigator.of(dialogContext).pop(true),
            ),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await _cubit.power(FieldPowerAction.reboot);
    }
  }
}
