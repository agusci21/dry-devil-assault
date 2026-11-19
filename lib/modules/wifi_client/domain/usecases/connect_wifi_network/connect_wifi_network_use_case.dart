import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/integrations/wireless/i_monitor_mode_manager.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/connect_wifi_network/i_connect_wifi_network_use_case.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/connect_wifi_network/input_output/connect_wifi_network/connect_wifi_network_input.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/connect_wifi_network/input_output/connect_wifi_network/connect_wifi_network_output.dart';
import 'package:dry_devil/modules/wifi_client/services/wifi_client/i_wifi_client_service.dart';
import 'package:dry_devil/modules/wifi_client/services/wifi_client/input_output/connect_wifi_network/connect_wifi_network_input.dart'
    as service;
import 'package:dry_devil/modules/wifi_client/services/wifi_client/input_output/connect_wifi_network/connect_wifi_network_output.dart'
    as service;

/// `IConnectWifiNetworkUseCase` implementation.
///
/// Guard: while a monitor-mode lease exists the adapter is owned by a wireless
/// attack and NetworkManager is stopped, so joining a network would fight that
/// run. This use case only refuses; it never tears the monitor mode down.
final class ConnectWifiNetworkUseCase implements IConnectWifiNetworkUseCase {
  ConnectWifiNetworkUseCase({
    required IWifiClientService service,
    required IMonitorModeManager monitorModeManager,
  }) : _service = service,
       _monitorModeManager = monitorModeManager;

  /// Operation rejected because an active monitor-mode lease owns the adapter.
  static const String monitorModeActiveCode = 'wifi_monitor_mode_active';

  final IWifiClientService _service;
  final IMonitorModeManager _monitorModeManager;

  @override
  Future<ConnectWifiNetworkOutput> execute(
    ConnectWifiNetworkInput input,
  ) async {
    final lease = await _monitorModeManager.loadLease();
    final leaseError = lease.errorOrNull;
    if (leaseError != null) {
      return ConnectWifiNetworkFailed(leaseError);
    }
    if (lease.valueOrNull != null) {
      return const ConnectWifiNetworkFailed(
        InvalidOperation(monitorModeActiveCode),
      );
    }
    final output = await _service.connect(
      service.ConnectWifiNetworkInput(
        ssid: input.ssid,
        password: input.password,
        interfaceName: input.interfaceName,
      ),
    );
    return switch (output) {
      service.ConnectWifiNetworkSuccess() => const ConnectWifiNetworkSuccess(),
      service.ConnectWifiNetworkFailed(:final error) =>
        ConnectWifiNetworkFailed(error),
    };
  }
}
