import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/home/components/home_panel/home_panel.dart';
import 'package:dry_devil/modules/home/components/system_info_panel/cubit/system_info_cubit.dart';
import 'package:dry_devil/modules/home/services/system_info/input_output/get_system_info/get_system_info_output.dart';
import 'package:dry_devil/modules/software/components/software_requirements_panel/cubit/software_requirements_cubit.dart';
import 'package:dry_devil/modules/wifi_client/components/wifi_client_panel/cubit/wifi_client_cubit.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/connect_wifi_network/i_connect_wifi_network_use_case.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/connect_wifi_network/input_output/connect_wifi_network/connect_wifi_network_input.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/connect_wifi_network/input_output/connect_wifi_network/connect_wifi_network_output.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/disconnect_wifi/i_disconnect_wifi_use_case.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/disconnect_wifi/input_output/disconnect_wifi/disconnect_wifi_input.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/disconnect_wifi/input_output/disconnect_wifi/disconnect_wifi_output.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/forget_wifi_network/i_forget_wifi_network_use_case.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/forget_wifi_network/input_output/forget_wifi_network/forget_wifi_network_input.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/forget_wifi_network/input_output/forget_wifi_network/forget_wifi_network_output.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/load_wifi_status/i_load_wifi_status_use_case.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/load_wifi_status/input_output/load_wifi_status/load_wifi_status_input.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/load_wifi_status/input_output/load_wifi_status/load_wifi_status_output.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/scan_wifi_networks/i_scan_wifi_networks_use_case.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/scan_wifi_networks/input_output/scan_wifi_networks/scan_wifi_networks_input.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/scan_wifi_networks/input_output/scan_wifi_networks/scan_wifi_networks_output.dart';
import 'package:dry_devil/modules/wifi_client/entities/wifi_network.dart';
import 'package:dry_devil/modules/wifi_client/entities/wifi_status.dart';

import '../../../test_helpers.dart';
import '../../software/software_test_helpers.dart';

void main() {
  testWidgets('shows software requirements and system information', (
    tester,
  ) async {
    final systemCubit = SystemInfoCubit(
      service: FakeSystemInfoService(GetSystemInfoSuccess(buildSystemInfo())),
    );
    final softwareCubit = SoftwareRequirementsCubit(
      service: FakeSoftwareService(),
    );
    addTearDown(systemCubit.close);
    addTearDown(softwareCubit.close);

    await tester.pumpWidget(
      wrap(
        SizedBox(
          height: 600,
          child: HomePanel(
            systemInfoCubit: systemCubit,
            softwareCubit: softwareCubit,
            wifiCubit: _wifiCubit(),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('Software requerido'), findsOneWidget);
    expect(
      find.text('Todo el software requerido está instalado.'),
      findsOneWidget,
    );
    expect(find.text('Sistema operativo'), findsOneWidget);
    expect(find.text('Raspbian GNU/Linux 12'), findsOneWidget);
  });

  testWidgets('renders while system information is still loading', (
    tester,
  ) async {
    final systemCompleter = Completer<GetSystemInfoOutput>();
    final systemCubit = SystemInfoCubit(
      service: CompleterSystemInfoService(systemCompleter),
    );
    final softwareCubit = SoftwareRequirementsCubit(
      service: FakeSoftwareService(),
    );
    addTearDown(systemCubit.close);
    addTearDown(softwareCubit.close);

    await tester.pumpWidget(
      wrap(
        SizedBox(
          height: 600,
          child: HomePanel(
            systemInfoCubit: systemCubit,
            softwareCubit: softwareCubit,
            wifiCubit: _wifiCubit(),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    systemCompleter.complete(GetSystemInfoSuccess(buildSystemInfo()));
    await tester.pump();
  });
}

WifiClientCubit _wifiCubit() => WifiClientCubit(
  scanNetworks: _FakeScanWifiNetworks(),
  loadStatus: _FakeLoadWifiStatus(),
  connectNetwork: _FakeConnectWifi(),
  disconnectWifi: _FakeDisconnectWifi(),
  forgetNetwork: _FakeForgetWifi(),
);

final class _FakeScanWifiNetworks implements IScanWifiNetworksUseCase {
  @override
  Future<ScanWifiNetworksOutput> execute(ScanWifiNetworksInput input) async =>
      const ScanWifiNetworksSuccess(<WifiNetwork>[]);
}

final class _FakeLoadWifiStatus implements ILoadWifiStatusUseCase {
  @override
  Future<LoadWifiStatusOutput> execute(LoadWifiStatusInput input) async =>
      const LoadWifiStatusSuccess(WifiStatus());
}

final class _FakeConnectWifi implements IConnectWifiNetworkUseCase {
  @override
  Future<ConnectWifiNetworkOutput> execute(
    ConnectWifiNetworkInput input,
  ) async => const ConnectWifiNetworkSuccess();
}

final class _FakeDisconnectWifi implements IDisconnectWifiUseCase {
  @override
  Future<DisconnectWifiOutput> execute(DisconnectWifiInput input) async =>
      const DisconnectWifiSuccess();
}

final class _FakeForgetWifi implements IForgetWifiNetworkUseCase {
  @override
  Future<ForgetWifiNetworkOutput> execute(ForgetWifiNetworkInput input) async =>
      const ForgetWifiNetworkSuccess();
}
