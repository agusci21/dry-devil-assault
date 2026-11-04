import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/entities/system_info.dart';
import 'package:dry_devil/integrations/app_lifecycle/i_app_lifecycle.dart';
import 'package:dry_devil/modules/home/services/system_info/i_system_info_service.dart';
import 'package:dry_devil/modules/home/services/system_info/input_output/get_system_info/get_system_info_input.dart';
import 'package:dry_devil/modules/home/services/system_info/input_output/get_system_info/get_system_info_output.dart';
import 'package:dry_devil/modules/remote_control/entities/bt_shell_status.dart';
import 'package:dry_devil/modules/remote_control/services/bt_shell/i_bt_shell_service.dart';
import 'package:dry_devil/modules/remote_control/services/bt_shell/input_output/read_bt_shell_status/read_bt_shell_status_input.dart';
import 'package:dry_devil/modules/remote_control/services/bt_shell/input_output/read_bt_shell_status/read_bt_shell_status_output.dart';
import 'package:dry_devil/modules/remote_control/services/bt_shell/input_output/set_bt_shell_enabled/set_bt_shell_enabled_input.dart';
import 'package:dry_devil/modules/remote_control/services/bt_shell/input_output/set_bt_shell_enabled/set_bt_shell_enabled_output.dart';

SystemInfo buildSystemInfo() {
  return const SystemInfo(
    hostname: 'pi',
    osName: 'Raspbian GNU/Linux 12',
    kernelVersion: '6.1.0-rpi',
    cpuModel: 'ARM Cortex-A53',
    uptimeSeconds: 3661,
    loadAverage1m: 0.10,
    loadAverage5m: 0.20,
    loadAverage15m: 0.30,
    memoryTotalBytes: 1024000 * 1024,
    memoryFreeBytes: 300000 * 1024,
    memoryAvailableBytes: 400000 * 1024,
    temperatureCelsius: 45.6,
    ipAddresses: ['192.168.1.2'],
  );
}

class FakeSystemInfoService implements ISystemInfoService {
  FakeSystemInfoService(this.output);
  final GetSystemInfoOutput output;

  @override
  Future<GetSystemInfoOutput> getSystemInfo(GetSystemInfoInput input) async =>
      output;
}

class CompleterSystemInfoService implements ISystemInfoService {
  CompleterSystemInfoService(this.completer);
  final Completer<GetSystemInfoOutput> completer;

  @override
  Future<GetSystemInfoOutput> getSystemInfo(GetSystemInfoInput input) =>
      completer.future;
}

class FakeAppLifecycle implements IAppLifecycle {
  int closeCalls = 0;

  @override
  Future<void> close() async => closeCalls++;
}

/// Deterministic [IBtShellService] for shell/settings widget tests.
final class FakeBtShellService implements IBtShellService {
  FakeBtShellService({
    this.readOutput = const ReadBtShellStatusSuccess(
      BtShellStatus(isInstalled: true, isEnabled: true, isActive: false),
    ),
  });

  ReadBtShellStatusOutput readOutput;
  SetBtShellEnabledOutput setOutput = const SetBtShellEnabledSuccess();
  int readCalls = 0;
  final List<bool> setCalls = <bool>[];

  @override
  Future<ReadBtShellStatusOutput> readStatus(
    ReadBtShellStatusInput input,
  ) async {
    readCalls++;
    return readOutput;
  }

  @override
  Future<SetBtShellEnabledOutput> setEnabled(
    SetBtShellEnabledInput input,
  ) async {
    setCalls.add(input.enabled);
    return setOutput;
  }
}

Widget wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

/// Sets a test viewport. Use `Size(1024, 768)` for the regular layout and
/// `Size(320, 480)` for the Raspberry Pi 3.5" LCD compact layout.
void setViewport(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}
