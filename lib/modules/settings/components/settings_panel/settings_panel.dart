import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_expansion_panel.dart';
import 'package:dry_devil/core/widgets/dd_progress.dart';
import 'package:dry_devil/core/widgets/dd_scroll_area.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/infrastructure/ioc_manager.dart';
import 'package:dry_devil/modules/field_control/components/field_control_section/field_control_section.dart';
import 'package:dry_devil/modules/field_control/components/usb_port_section/usb_port_section.dart';
import 'package:dry_devil/modules/openvas/components/openvas_settings_section/openvas_settings_section.dart';
import 'package:dry_devil/modules/remote_control/components/remote_access_section/remote_access_section.dart';
import 'package:dry_devil/modules/remote_control/components/remote_control_section/remote_control_section.dart';
import 'package:dry_devil/modules/settings/components/settings_panel/cubit/settings_cubit.dart';
import 'package:dry_devil/modules/settings/components/settings_panel/cubit/settings_state.dart';
import 'package:dry_devil/modules/settings/components/settings_panel/widgets/bettercap_module_section.dart';
import 'package:dry_devil/modules/settings/components/settings_panel/widgets/debug_console_section.dart';
import 'package:dry_devil/modules/settings/components/settings_panel/widgets/log_directory_section.dart';
import 'package:dry_devil/modules/settings/components/settings_panel/widgets/log_level_section.dart';
import 'package:dry_devil/modules/settings/components/settings_panel/widgets/settings_restart_dialog.dart';
import 'package:dry_devil/modules/trusted_devices/components/trusted_devices_section/cubit/trusted_devices_cubit.dart';
import 'package:dry_devil/modules/trusted_devices/components/trusted_devices_section/trusted_devices_section.dart';
import 'package:dry_devil/modules/wifi_hotspot/components/hotspot_panel/hotspot_panel.dart';

/// Settings feature component.
///
/// Section navigation and the save action live in the shell appbar, so the
/// body only renders the active section plus the saved/error feedback. Every
/// control is touch-only; primary actions keep the 48 lpx minimum target and
/// only the level/port presets use the dense variant.
final class SettingsPanel extends StatefulWidget {
  const SettingsPanel({
    super.key,
    this.cubit,
    this.ownsCubit = true,
    this.trustedDevicesCubit,
  });

  final SettingsCubit? cubit;

  /// Whether this component must close the cubit when disposed.
  final bool ownsCubit;

  /// Cubit shared with the shell app bar; when absent the panel owns one.
  final TrustedDevicesCubit? trustedDevicesCubit;

  @override
  State<SettingsPanel> createState() => _SettingsPanelState();
}

class _SettingsPanelState extends State<SettingsPanel> {
  late final SettingsCubit _cubit =
      widget.cubit ?? IoCManager.get<SettingsCubit>();

  /// Lazy: only created when no shared cubit is injected.
  TrustedDevicesCubit? _ownedTrustedDevices;
  TrustedDevicesCubit? get _trustedDevicesOrNull {
    final injected = widget.trustedDevicesCubit;
    if (injected != null) return injected;
    final owned = _ownedTrustedDevices;
    if (owned != null) return owned;
    if (!IoCManager.isRegistered<TrustedDevicesCubit>()) return null;
    try {
      return _ownedTrustedDevices = IoCManager.get<TrustedDevicesCubit>();
    } on Object {
      return null;
    }
  }

  Widget _buildTrustedDevicesSection() {
    final cubit = _trustedDevicesOrNull;
    if (cubit == null) {
      return const DdAlert(
        message: 'Dispositivos de confianza no disponibles.',
      );
    }
    return TrustedDevicesSection(cubit: cubit);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _cubit.load();
    });
  }

  @override
  void dispose() {
    _ownedTrustedDevices?.close();
    if (widget.ownsCubit) _cubit.close();
    super.dispose();
  }

  void _showRestartDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => SettingsRestartDialog(
        onRestart: () {
          Navigator.of(dialogContext).pop();
          _cubit.restart();
        },
        onLater: () => Navigator.of(dialogContext).pop(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<SettingsCubit, SettingsState>(
      bloc: _cubit,
      listenWhen: (previous, current) => !previous.saved && current.saved,
      listener: (context, state) => _showRestartDialog(context),
      child: BlocBuilder<SettingsCubit, SettingsState>(
        bloc: _cubit,
        builder: (context, state) {
          if (state.isLoading) {
            return const DdProgress(label: 'Cargando ajustes…');
          }

          final error = state.error;

          return DdScrollArea(
            hideControlsWhenNotScrollable: true,
            buttonSize: 40,
            padding: const EdgeInsets.all(DdSpacing.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (error != null) ...[
                  DdAlert(message: error.message),
                  const SizedBox(height: DdSpacing.sm),
                ],
                if (state.isSaving) ...[
                  const DdText(
                    'Guardando…',
                    variant: DdTextVariant.caption,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: DdSpacing.sm),
                ],
                switch (state.section) {
                  SettingsSection.general => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      LogLevelSection(
                        logLevel: state.settings.logLevel,
                        onChanged: _cubit.setLogLevel,
                      ),
                      const SizedBox(height: DdSpacing.sm),
                      DebugConsoleSection(
                        enabled: state.settings.debugHttpEnabled,
                        port: state.settings.debugHttpPort,
                        onEnabledChanged: _cubit.setDebugEnabled,
                        onPortChanged: _cubit.setDebugPort,
                      ),
                      const SizedBox(height: DdSpacing.sm),
                      LogDirectorySection(
                        configuredDirectory: state.configuredLogDirectory,
                        browsePath: state.browsePath,
                        writable: state.writable,
                        directories: state.directories,
                        hasCustomDirectory: state.settings.logDirectory != null,
                        onReset: _cubit.clearLogDirectory,
                        onUp: _cubit.goUp,
                        onSelect: _cubit.selectCurrentDirectory,
                        onOpen: _cubit.openDirectory,
                      ),
                    ],
                  ),
                  // La sección comparte el cubit con las acciones del app bar.
                  SettingsSection.trustedDevices =>
                    _buildTrustedDevicesSection(),
                  SettingsSection.bettercap => BettercapModuleSection(
                    level: state.settings.bettercapNmapAssistLevel,
                    onChanged: _cubit.setNmapAssistLevel,
                  ),
                  SettingsSection.openvas => const OpenVasSettingsSection(),
                  SettingsSection.remoteControl => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const DdExpansionPanel(
                        title: 'Bluetooth',
                        subtitle: 'Terminal, control y servicios del equipo',
                        icon: Icons.bluetooth,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            FieldControlSection(),
                            SizedBox(height: DdSpacing.sm),
                            RemoteControlSection(),
                          ],
                        ),
                      ),
                      const SizedBox(height: DdSpacing.sm),
                      const DdExpansionPanel(
                        title: 'Red WiFi propia',
                        subtitle: 'Punto de acceso y QR para unirse',
                        icon: Icons.wifi_tethering,
                        initiallyExpanded: true,
                        child: HotspotPanel(embedded: true),
                      ),
                      const SizedBox(height: DdSpacing.sm),
                      const RemoteAccessSection(),
                    ],
                  ),
                  SettingsSection.usbPort => const UsbPortSection(),
                },
              ],
            ),
          );
        },
      ),
    );
  }
}
