import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/shell/components/app_shell/cubit/app_shell_cubit.dart';
import 'package:dry_devil/modules/shell/components/app_shell/cubit/app_shell_state.dart';
import 'package:dry_devil/modules/shell/entities/feature_option.dart';

import '../../test_helpers.dart';

void main() {
  group('AppShellCubit', () {
    test('starts on home with the panel expanded', () {
      final cubit = AppShellCubit(appLifecycle: FakeAppLifecycle());
      expect(cubit.state.selected, FeatureOption.home);
      expect(cubit.state.panelExpanded, isTrue);
    });

    test('select changes the selected feature', () {
      final cubit = AppShellCubit(appLifecycle: FakeAppLifecycle());
      cubit.select(FeatureOption.networkScan);
      expect(cubit.state.selected, FeatureOption.networkScan);
      expect(cubit.state.panelExpanded, isTrue);
    });

    test('togglePanel flips the expanded flag', () {
      final cubit = AppShellCubit(appLifecycle: FakeAppLifecycle());
      cubit.togglePanel();
      expect(cubit.state.panelExpanded, isFalse);
      cubit.togglePanel();
      expect(cubit.state.panelExpanded, isTrue);
    });

    test('closeApp delegates to the app lifecycle', () {
      final lifecycle = FakeAppLifecycle();
      final cubit = AppShellCubit(appLifecycle: lifecycle);
      cubit.closeApp();
      expect(lifecycle.closeCalls, 1);
    });
  });

  group('AppShellState', () {
    test('copyWith preserves unchanged fields', () {
      const state = AppShellState(
        selected: FeatureOption.home,
        panelExpanded: true,
      );
      final copy = state.copyWith(selected: FeatureOption.settings);
      expect(copy.selected, FeatureOption.settings);
      expect(copy.panelExpanded, isTrue);
    });

    test('copyWith can replace panelExpanded', () {
      const state = AppShellState(
        selected: FeatureOption.home,
        panelExpanded: true,
      );
      expect(state.copyWith(panelExpanded: false).panelExpanded, isFalse);
    });

    test('is value-equal', () {
      const a = AppShellState(
        selected: FeatureOption.home,
        panelExpanded: true,
      );
      const b = AppShellState(
        selected: FeatureOption.home,
        panelExpanded: true,
      );
      expect(a, equals(b));
      expect(a.hashCode, b.hashCode);
    });
  });
}
