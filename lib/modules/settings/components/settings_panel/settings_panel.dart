import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_progress.dart';
import 'package:dry_devil/core/widgets/dd_scroll_area.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/infrastructure/ioc_manager.dart';
import 'package:dry_devil/modules/settings/components/settings_panel/cubit/settings_cubit.dart';
import 'package:dry_devil/modules/settings/components/settings_panel/cubit/settings_state.dart';
import 'package:dry_devil/modules/settings/components/settings_panel/widgets/debug_console_section.dart';
import 'package:dry_devil/modules/settings/components/settings_panel/widgets/log_directory_section.dart';
import 'package:dry_devil/modules/settings/components/settings_panel/widgets/log_level_section.dart';

/// Settings feature component.
///
/// A single scrollable screen with three collapsible sections (log level,
/// debug console and log directory) plus a permanent save action. Every
/// control is touch-only; primary actions keep the 48 lpx minimum target and
/// only the level/port presets use the dense variant.
final class SettingsPanel extends StatefulWidget {
  const SettingsPanel({super.key, this.cubit, this.ownsCubit = true});

  final SettingsCubit? cubit;

  /// Whether this component must close the cubit when disposed.
  final bool ownsCubit;

  @override
  State<SettingsPanel> createState() => _SettingsPanelState();
}

class _SettingsPanelState extends State<SettingsPanel> {
  late final SettingsCubit _cubit =
      widget.cubit ?? IoCManager.get<SettingsCubit>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _cubit.load();
    });
  }

  @override
  void dispose() {
    if (widget.ownsCubit) _cubit.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<SettingsCubit, SettingsState>(
      bloc: _cubit,
      builder: (context, state) {
        if (state.isLoading) {
          return const DdProgress(label: 'Cargando ajustes…');
        }

        final error = state.error;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: DdScrollArea(
                padding: const EdgeInsets.all(DdSpacing.sm),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (error != null) ...[
                      DdAlert(message: error.message),
                      const SizedBox(height: DdSpacing.sm),
                    ],
                    if (state.saved) ...[
                      const DdAlert(
                        message: 'Ajustes guardados. Reinicia para aplicarlos.',
                      ),
                      const SizedBox(height: DdSpacing.sm),
                      DdButton(
                        key: const Key('settings-restart'),
                        label: 'Reiniciar ahora',
                        icon: Icons.restart_alt,
                        onPressed: _cubit.restart,
                      ),
                      const SizedBox(height: DdSpacing.sm),
                    ],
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
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(DdSpacing.sm),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  DdButton(
                    key: const Key('settings-save'),
                    label: 'Guardar',
                    icon: Icons.save,
                    onPressed: state.isSaving ? null : _cubit.save,
                  ),
                  if (state.isSaving) ...[
                    const SizedBox(height: DdSpacing.xs),
                    const DdText(
                      'Guardando…',
                      variant: DdTextVariant.caption,
                      textAlign: TextAlign.center,
                    ),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
