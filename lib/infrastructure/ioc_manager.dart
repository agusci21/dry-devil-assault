import 'package:dry_devil/core/logging/i_app_logger.dart';
import 'package:dry_devil/core/logging/i_log_feed.dart';
import 'package:dry_devil/core/logging/noop_app_logger.dart';
import 'package:dry_devil/infrastructure/sharing_composition.dart';
import 'package:dry_devil/infrastructure/trusted_devices_composition.dart';
import 'package:dry_devil/infrastructure/trusted_identity_composition.dart';
import 'package:dry_devil/integrations/app_lifecycle/app_lifecycle.dart';
import 'package:dry_devil/integrations/app_lifecycle/i_app_lifecycle.dart';
import 'package:dry_devil/integrations/app_shutdown/app_shutdown_coordinator.dart';
import 'package:dry_devil/integrations/app_shutdown/i_app_shutdown_coordinator.dart';
import 'package:dry_devil/integrations/audit_tools/audit_tool_installer.dart';
import 'package:dry_devil/integrations/audit_tools/i_audit_tool_installer.dart';
import 'package:dry_devil/integrations/bettercap/bettercap_api_client_factory.dart';
import 'package:dry_devil/integrations/bettercap/bettercap_caplet_store.dart';
import 'package:dry_devil/integrations/bettercap/bettercap_event_channel.dart';
import 'package:dry_devil/integrations/bettercap/bettercap_event_exporter.dart';
import 'package:dry_devil/integrations/bettercap/bettercap_network_interfaces_source.dart';
import 'package:dry_devil/integrations/bettercap/bettercap_port_allocator.dart';
import 'package:dry_devil/integrations/bettercap/bettercap_port_probe.dart';
import 'package:dry_devil/integrations/bettercap/i_bettercap_api_client_factory.dart';
import 'package:dry_devil/integrations/bettercap/i_bettercap_caplet_store.dart';
import 'package:dry_devil/integrations/bettercap/i_bettercap_event_exporter.dart';
import 'package:dry_devil/integrations/bettercap/i_network_interfaces_source.dart';
import 'package:dry_devil/integrations/bettercap/i_port_allocator.dart';
import 'package:dry_devil/integrations/bettercap/i_port_probe.dart';
import 'package:dry_devil/integrations/crypto/i_crypto_engine.dart';
import 'package:dry_devil/integrations/device/device_identity.dart';
import 'package:dry_devil/integrations/device/i_device_identity.dart';
import 'package:dry_devil/integrations/dos_tools/dos_tool_probe.dart';
import 'package:dry_devil/integrations/dos_tools/i_dos_tool_probe.dart';
import 'package:dry_devil/integrations/filesystem/directory_browser.dart';
import 'package:dry_devil/integrations/filesystem/i_directory_browser.dart';
import 'package:dry_devil/integrations/hashcat/hashcat_files.dart';
import 'package:dry_devil/integrations/hashcat/hashcat_resources.dart';
import 'package:dry_devil/integrations/hashcat/i_hashcat_files.dart';
import 'package:dry_devil/integrations/hashcat/i_hashcat_resources.dart';
import 'package:dry_devil/integrations/hcx_output/hcx_capture_files.dart';
import 'package:dry_devil/integrations/hotspot/hotspot_runtime_file.dart';
import 'package:dry_devil/integrations/hotspot/i_hotspot_runtime_file.dart';
import 'package:dry_devil/integrations/hcx_output/i_hcx_capture_files.dart';
import 'package:dry_devil/integrations/identity/i_identity_store.dart';
import 'package:dry_devil/integrations/injector/i_injector.dart';
import 'package:dry_devil/integrations/injector/injector.dart';
import 'package:dry_devil/integrations/logging/in_memory_log_sink.dart';
import 'package:dry_devil/integrations/logging/logging_process_runner.dart';
import 'package:dry_devil/integrations/msf_output/i_msf_rc_output.dart';
import 'package:dry_devil/integrations/msf_output/msf_rc_output.dart';
import 'package:dry_devil/integrations/msf_search/i_msf_search.dart';
import 'package:dry_devil/integrations/msf_search/msf_search.dart';
import 'package:dry_devil/integrations/network/i_local_address_source.dart';
import 'package:dry_devil/integrations/network/local_address_source.dart';
import 'package:dry_devil/integrations/nmap_output/i_nmap_xml_output.dart';
import 'package:dry_devil/integrations/nmap_output/nmap_xml_output.dart';
import 'package:dry_devil/integrations/nse_scripts/i_nse_script_index.dart';
import 'package:dry_devil/integrations/nse_scripts/nse_script_index.dart';
import 'package:dry_devil/integrations/openvas/docker_compose_runtime.dart';
import 'package:dry_devil/integrations/openvas/gvm_bridge_client.dart';
import 'package:dry_devil/integrations/openvas/gvm_server_discovery.dart';
import 'package:dry_devil/integrations/openvas/i_docker_compose_runtime.dart';
import 'package:dry_devil/integrations/openvas/i_gvm_bridge_client.dart';
import 'package:dry_devil/integrations/openvas/i_gvm_server_discovery.dart';
import 'package:dry_devil/integrations/openvas/i_openvas_endpoint_source.dart';
import 'package:dry_devil/integrations/openvas/i_openvas_requirements_probe.dart';
import 'package:dry_devil/integrations/openvas/openvas_endpoint_source.dart';
import 'package:dry_devil/integrations/openvas/openvas_requirements_probe.dart';
import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/integrations/process/process_runner.dart';
import 'package:dry_devil/integrations/security/hotspot_credentials_generator.dart';
import 'package:dry_devil/integrations/security/i_hotspot_credentials_generator.dart';
import 'package:dry_devil/integrations/security/i_token_generator.dart';
import 'package:dry_devil/integrations/security/token_generator.dart';
import 'package:dry_devil/integrations/sharing/i_sharing_files.dart';
import 'package:dry_devil/integrations/sharing/sharing_files.dart';
import 'package:dry_devil/integrations/tls/i_tls_certificate_provider.dart';
import 'package:dry_devil/integrations/tls/tls_certificate_provider.dart';
import 'package:dry_devil/integrations/router_admin/chromedriver_browser_audit.dart';
import 'package:dry_devil/integrations/router_admin/i_router_admin_probe.dart';
import 'package:dry_devil/integrations/router_admin/i_router_browser_audit.dart';
import 'package:dry_devil/integrations/router_admin/i_router_gateway_source.dart';
import 'package:dry_devil/integrations/router_admin/i_router_tool_detector.dart';
import 'package:dry_devil/integrations/router_admin/i_router_wordlist_downloader.dart';
import 'package:dry_devil/integrations/router_admin/router_admin_probe.dart';
import 'package:dry_devil/integrations/router_admin/router_cli_audit.dart';
import 'package:dry_devil/integrations/router_admin/router_gateway_source.dart';
import 'package:dry_devil/integrations/router_admin/router_tool_detector.dart';
import 'package:dry_devil/integrations/router_admin/router_wordlist_downloader.dart';
import 'package:dry_devil/integrations/storage/hive_bettercap_store.dart';
import 'package:dry_devil/integrations/storage/hive_dos_history_store.dart';
import 'package:dry_devil/integrations/storage/hive_handshake_history_store.dart';
import 'package:dry_devil/integrations/storage/hive_hashcat_job_store.dart';
import 'package:dry_devil/integrations/storage/hive_hotspot_store.dart';
import 'package:dry_devil/integrations/storage/hive_nmap_history_store.dart';
import 'package:dry_devil/integrations/storage/hive_settings_store.dart';
import 'package:dry_devil/integrations/storage/hive_trusted_devices_store.dart';
import 'package:dry_devil/integrations/storage/hive_vulnerability_scan_store.dart';
import 'package:dry_devil/integrations/storage/i_bettercap_store.dart';
import 'package:dry_devil/integrations/storage/i_dos_history_store.dart';
import 'package:dry_devil/integrations/storage/i_handshake_history_store.dart';
import 'package:dry_devil/integrations/storage/i_hashcat_job_store.dart';
import 'package:dry_devil/integrations/storage/i_hotspot_store.dart';
import 'package:dry_devil/integrations/storage/i_nmap_history_store.dart';
import 'package:dry_devil/integrations/storage/i_settings_store.dart';
import 'package:dry_devil/integrations/storage/i_vulnerability_scan_store.dart';
import 'package:dry_devil/integrations/system_info_source/i_system_info_source.dart';
import 'package:dry_devil/integrations/system_info_source/system_info_source.dart';
import 'package:dry_devil/integrations/systemd/i_remote_access_daemon.dart';
import 'package:dry_devil/integrations/systemd/remote_access_daemon.dart';
import 'package:dry_devil/integrations/vuln_tools/i_vuln_tool_probe.dart';
import 'package:dry_devil/integrations/vuln_tools/vuln_tool_probe.dart';
import 'package:dry_devil/integrations/wireless/i_monitor_mode_lease_store.dart';
import 'package:dry_devil/integrations/wireless/i_monitor_mode_manager.dart';
import 'package:dry_devil/integrations/wireless/monitor_mode_manager.dart';
import 'package:dry_devil/integrations/wireless/runtime_monitor_mode_lease_store.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/cubit/bettercap_cubit.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/bettercap_engine_repository.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/i_bettercap_engine_repository.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/i_bettercap_run_recorder.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_history/bettercap_history_repository.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_history/bettercap_run_recorder.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_history/i_bettercap_history_repository.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_settings/bettercap_settings_repository.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_settings/i_bettercap_settings_repository.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/bettercap_engine_service.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/i_bettercap_engine_service.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_history/bettercap_history_service.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_history/i_bettercap_history_service.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_nmap_assist/bettercap_nmap_assist_service.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_nmap_assist/i_bettercap_nmap_assist_service.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_plan/bettercap_plan_service.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_plan/i_bettercap_plan_service.dart';
import 'package:dry_devil/modules/control_api/codec/ndjson_codec.dart';
import 'package:dry_devil/modules/control_api/services/control_http/control_http_server.dart';
import 'package:dry_devil/modules/control_api/services/control_http/i_control_http_server.dart';
import 'package:dry_devil/modules/control_api/services/control_server/control_server.dart';
import 'package:dry_devil/modules/control_api/services/control_server/i_control_server.dart';
import 'package:dry_devil/modules/control_api/services/control_server/input_output/start_control_server_input.dart';
import 'package:dry_devil/modules/control_api/services/control_trust/control_trust_gate.dart';
import 'package:dry_devil/modules/control_api/services/control_trust/i_control_trust_gate.dart';
import 'package:dry_devil/modules/control_api/services/operations/dos/dos_capabilities_operation.dart';
import 'package:dry_devil/modules/control_api/services/operations/dos/dos_history_operation.dart';
import 'package:dry_devil/modules/control_api/services/operations/dos/dos_start_operation.dart';
import 'package:dry_devil/modules/control_api/services/operations/dos/dos_stop_operation.dart';
import 'package:dry_devil/modules/control_api/services/operations/field_data_port_operation.dart';
import 'package:dry_devil/modules/control_api/services/operations/i_operation_registry.dart';
import 'package:dry_devil/modules/control_api/services/operations/i_operation_ui_bus.dart';
import 'package:dry_devil/modules/control_api/services/operations/nmap_scan_operation.dart';
import 'package:dry_devil/modules/control_api/services/operations/operation_registry.dart';
import 'package:dry_devil/modules/control_api/services/operations/operation_ui_bus.dart';
import 'package:dry_devil/modules/control_api/services/operations/system_ping_operation.dart';
import 'package:dry_devil/modules/control_api/services/operations/trusted_devices/trusted_devices_operations.dart';
import 'package:dry_devil/modules/control_api/services/operations/wifi/wifi_connect_operation.dart';
import 'package:dry_devil/modules/control_api/services/operations/wifi/wifi_disconnect_operation.dart';
import 'package:dry_devil/modules/control_api/services/operations/wifi/wifi_forget_operation.dart';
import 'package:dry_devil/modules/control_api/services/operations/wifi/wifi_scan_operation.dart';
import 'package:dry_devil/modules/control_api/services/operations/wifi/wifi_status_operation.dart';
import 'package:dry_devil/modules/debug_http/repositories/debug_events/debug_events_repository.dart';
import 'package:dry_devil/modules/debug_http/repositories/debug_events/i_debug_events_repository.dart';
import 'package:dry_devil/modules/debug_http/services/debug_http/debug_http_service.dart';
import 'package:dry_devil/modules/debug_http/services/debug_http/i_debug_http_service.dart';
import 'package:dry_devil/modules/dos/components/dos_panel/cubit/dos_cubit.dart';
import 'package:dry_devil/modules/dos/repositories/dos/dos_repository.dart';
import 'package:dry_devil/modules/dos/repositories/dos/i_dos_repository.dart';
import 'package:dry_devil/modules/dos/repositories/dos_history/dos_history_repository.dart';
import 'package:dry_devil/modules/dos/repositories/dos_history/i_dos_history_repository.dart';
import 'package:dry_devil/modules/dos/services/catalog/dos_technique_catalog.dart';
import 'package:dry_devil/modules/dos/services/dos_service.dart';
import 'package:dry_devil/modules/dos/services/i_dos_service.dart';
import 'package:dry_devil/modules/dos/services/supervisor/dos_process_supervisor.dart';
import 'package:dry_devil/modules/field_control/components/field_control_section/cubit/field_control_cubit.dart';
import 'package:dry_devil/modules/field_control/repositories/field_control/field_control_repository.dart';
import 'package:dry_devil/modules/field_control/repositories/field_control/i_field_control_repository.dart';
import 'package:dry_devil/modules/field_control/services/field_control/field_control_service.dart';
import 'package:dry_devil/modules/field_control/services/field_control/i_field_control_service.dart';
import 'package:dry_devil/modules/handshake/components/handshake_history_panel/cubit/handshake_history_cubit.dart';
import 'package:dry_devil/modules/handshake/components/handshake_panel/cubit/handshake_cubit.dart';
import 'package:dry_devil/modules/handshake/domain/usecases/network_activity/i_load_network_activity_use_case.dart';
import 'package:dry_devil/modules/handshake/domain/usecases/network_activity/load_network_activity_use_case.dart';
import 'package:dry_devil/modules/handshake/repositories/handshake/handshake_repository.dart';
import 'package:dry_devil/modules/handshake/repositories/handshake/i_handshake_repository.dart';
import 'package:dry_devil/modules/handshake/repositories/handshake_history/handshake_history_repository.dart';
import 'package:dry_devil/modules/handshake/repositories/handshake_history/i_handshake_history_repository.dart';
import 'package:dry_devil/modules/handshake/services/handshake/handshake_service.dart';
import 'package:dry_devil/modules/handshake/services/handshake/i_handshake_service.dart';
import 'package:dry_devil/modules/handshake/services/handshake_history/handshake_history_service.dart';
import 'package:dry_devil/modules/handshake/services/handshake_history/i_handshake_history_service.dart';
import 'package:dry_devil/modules/handshake/services/parser/handshake_parser.dart';
import 'package:dry_devil/modules/router_audit/components/router_audit_panel/cubit/router_audit_cubit.dart';
import 'package:dry_devil/modules/router_audit/repositories/router_audit/i_router_audit_repository.dart';
import 'package:dry_devil/modules/router_audit/repositories/router_audit/router_audit_repository.dart';
import 'package:dry_devil/modules/router_audit/services/router_audit/i_router_audit_service.dart';
import 'package:dry_devil/modules/router_audit/services/router_audit/router_audit_service.dart';
import 'package:dry_devil/modules/router_audit/services/router_wordlist/router_wordlist_service.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_cubit.dart';
import 'package:dry_devil/modules/hashcat/repositories/hashcat/hashcat_repository.dart';
import 'package:dry_devil/modules/hashcat/repositories/hashcat/i_hashcat_repository.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/hashcat_service.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/i_hashcat_service.dart';
import 'package:dry_devil/modules/home/components/system_info_panel/cubit/system_info_cubit.dart';
import 'package:dry_devil/modules/home/repositories/system_info/i_system_info_repository.dart';
import 'package:dry_devil/modules/home/repositories/system_info/system_info_repository.dart';
import 'package:dry_devil/modules/home/services/system_info/i_system_info_service.dart';
import 'package:dry_devil/modules/home/services/system_info/system_info_service.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/cubit/nmap_cubit.dart';
import 'package:dry_devil/modules/nmap/components/nmap_history_panel/cubit/nmap_history_cubit.dart';
import 'package:dry_devil/modules/nmap/repositories/nmap/i_nmap_repository.dart';
import 'package:dry_devil/modules/nmap/repositories/nmap/nmap_repository.dart';
import 'package:dry_devil/modules/nmap/repositories/nmap_history/i_nmap_history_repository.dart';
import 'package:dry_devil/modules/nmap/repositories/nmap_history/nmap_history_repository.dart';
import 'package:dry_devil/modules/nmap/services/command_builder/i_nmap_command_builder.dart';
import 'package:dry_devil/modules/nmap/services/command_builder/nmap_command_builder.dart';
import 'package:dry_devil/modules/nmap/services/nmap/i_nmap_service.dart';
import 'package:dry_devil/modules/nmap/services/nmap/nmap_service.dart';
import 'package:dry_devil/modules/nmap/services/nmap_history/i_nmap_history_service.dart';
import 'package:dry_devil/modules/nmap/services/nmap_history/nmap_history_service.dart';
import 'package:dry_devil/modules/nmap/services/nmap_run/i_nmap_run_service.dart';
import 'package:dry_devil/modules/nmap/services/nmap_run/nmap_run_service.dart';
import 'package:dry_devil/modules/nmap/services/report_parser/i_nmap_report_parser.dart';
import 'package:dry_devil/modules/nmap/services/report_parser/nmap_report_parser.dart';
import 'package:dry_devil/modules/openvas/components/openvas_settings_section/cubit/open_vas_settings_cubit.dart';
import 'package:dry_devil/modules/openvas/services/runtime/i_openvas_runtime_service.dart';
import 'package:dry_devil/modules/openvas/services/runtime/openvas_runtime_service.dart';
import 'package:dry_devil/modules/power/components/power_dial/cubit/power_cubit.dart';
import 'package:dry_devil/modules/power/repositories/power/i_power_repository.dart';
import 'package:dry_devil/modules/power/repositories/power/power_repository.dart';
import 'package:dry_devil/modules/power/services/power/i_power_service.dart';
import 'package:dry_devil/modules/power/services/power/power_service.dart';
import 'package:dry_devil/modules/remote_control/components/remote_access_section/cubit/remote_access_cubit.dart';
import 'package:dry_devil/modules/remote_control/components/remote_control_section/cubit/remote_control_cubit.dart';
import 'package:dry_devil/modules/remote_control/repositories/bt_shell/bt_shell_repository.dart';
import 'package:dry_devil/modules/remote_control/repositories/bt_shell/i_bt_shell_repository.dart';
import 'package:dry_devil/modules/remote_control/repositories/remote_access/i_remote_access_repository.dart';
import 'package:dry_devil/modules/remote_control/repositories/remote_access/remote_access_repository.dart';
import 'package:dry_devil/modules/remote_control/services/bt_shell/bt_shell_service.dart';
import 'package:dry_devil/modules/remote_control/services/bt_shell/i_bt_shell_service.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access/i_remote_access_service.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access/remote_access_service.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access_runtime/i_remote_access_runtime.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access_runtime/remote_access_runtime.dart';
import 'package:dry_devil/modules/remote_ui/screens/bettercap_ui_screen.dart';
import 'package:dry_devil/modules/remote_ui/screens/dos_ui_screen.dart';
import 'package:dry_devil/modules/remote_ui/screens/handshake_ui_screen.dart';
import 'package:dry_devil/modules/remote_ui/screens/history_ui_screen.dart';
import 'package:dry_devil/modules/remote_ui/screens/nmap_ui_screen.dart';
import 'package:dry_devil/modules/remote_ui/screens/settings_ui_screen.dart';
import 'package:dry_devil/modules/remote_ui/screens/sharing_ui_screen.dart';
import 'package:dry_devil/modules/remote_ui/screens/trusted_devices_ui_screen.dart';
import 'package:dry_devil/modules/remote_ui/screens/wifi_ui_screen.dart';
import 'package:dry_devil/modules/remote_ui/services/i_remote_ui_service.dart';
import 'package:dry_devil/modules/remote_ui/services/remote_ui_service.dart';
import 'package:dry_devil/modules/remote_ui/services/ui_screen_registry.dart';
import 'package:dry_devil/modules/settings/components/settings_panel/cubit/settings_cubit.dart';
import 'package:dry_devil/modules/settings/repositories/i_settings_repository.dart';
import 'package:dry_devil/modules/settings/repositories/settings_repository.dart';
import 'package:dry_devil/modules/settings/services/settings/i_settings_service.dart';
import 'package:dry_devil/modules/settings/services/settings/settings_service.dart';
import 'package:dry_devil/modules/sharing/components/sharing_panel/cubit/sharing_cubit.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/add_peer/i_add_peer_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/export_bundle/i_export_bundle_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/fetch_bundle/i_fetch_bundle_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/import_bundle/i_import_bundle_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_bundles/i_list_bundles_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_cracked_networks/i_list_cracked_networks_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_incoming_bundles/i_list_incoming_bundles_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_peers/i_list_peers_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_remote_bundles/i_list_remote_bundles_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/ping_peer/i_ping_peer_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/remove_peer/i_remove_peer_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/send_bundle/i_send_bundle_use_case.dart';
import 'package:dry_devil/modules/sharing/services/artifacts/i_artifact_transfer_service.dart';
import 'package:dry_devil/modules/sharing/services/peer/i_peer_client_service.dart';
import 'package:dry_devil/modules/shell/components/app_shell/cubit/app_shell_cubit.dart';
import 'package:dry_devil/modules/software/components/software_requirements_panel/cubit/software_requirements_cubit.dart';
import 'package:dry_devil/modules/software/repositories/software/i_software_repository.dart';
import 'package:dry_devil/modules/software/repositories/software/software_repository.dart';
import 'package:dry_devil/modules/software/services/software/i_software_service.dart';
import 'package:dry_devil/modules/software/services/software/software_service.dart';
import 'package:dry_devil/modules/trusted_devices/components/trusted_devices_section/cubit/trusted_devices_cubit.dart';
import 'package:dry_devil/modules/trusted_devices/domain/usecases/apply_trust_provisioning/apply_trust_provisioning_use_case.dart';
import 'package:dry_devil/modules/trusted_devices/domain/usecases/trusted_devices_client/trusted_devices_client.dart';
import 'package:dry_devil/modules/trusted_devices/repositories/trusted_devices/i_trusted_devices_repository.dart';
import 'package:dry_devil/modules/trusted_devices/repositories/trusted_devices/trusted_devices_repository.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_http/trust_http_api.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/i_trusted_identity_service.dart';
import 'package:dry_devil/modules/vulnerabilities/components/vulnerabilities_panel/cubit/vulnerabilities_cubit.dart';
import 'package:dry_devil/modules/vulnerabilities/repositories/exploit/exploit_repository.dart';
import 'package:dry_devil/modules/vulnerabilities/repositories/exploit/i_exploit_repository.dart';
import 'package:dry_devil/modules/vulnerabilities/repositories/vuln_history/i_vulnerability_history_repository.dart';
import 'package:dry_devil/modules/vulnerabilities/repositories/vuln_history/vulnerability_history_repository.dart';
import 'package:dry_devil/modules/vulnerabilities/repositories/vuln_scan/i_vuln_scan_repository.dart';
import 'package:dry_devil/modules/vulnerabilities/repositories/vuln_scan/vuln_scan_repository.dart';
import 'package:dry_devil/modules/vulnerabilities/services/command_builder/i_vuln_command_builder.dart';
import 'package:dry_devil/modules/vulnerabilities/services/command_builder/vuln_command_builder.dart';
import 'package:dry_devil/modules/vulnerabilities/services/exploit/exploit_service.dart';
import 'package:dry_devil/modules/vulnerabilities/services/exploit/i_exploit_service.dart';
import 'package:dry_devil/modules/vulnerabilities/services/exploit_catalog/exploit_catalog.dart';
import 'package:dry_devil/modules/vulnerabilities/services/exploit_catalog/i_exploit_catalog.dart';
import 'package:dry_devil/modules/vulnerabilities/services/vuln_history/i_vulnerability_history_service.dart';
import 'package:dry_devil/modules/vulnerabilities/services/vuln_history/vulnerability_history_service.dart';
import 'package:dry_devil/modules/vulnerabilities/services/vuln_scan/i_vuln_scan_service.dart';
import 'package:dry_devil/modules/vulnerabilities/services/vuln_scan/open_vas_detection_runner.dart';
import 'package:dry_devil/modules/vulnerabilities/services/vuln_scan/vuln_cli_step_runner.dart';
import 'package:dry_devil/modules/vulnerabilities/services/vuln_scan/vuln_output_parser.dart';
import 'package:dry_devil/modules/vulnerabilities/services/vuln_scan/vuln_scan_service.dart';
import 'package:dry_devil/modules/vulnerabilities/services/vuln_scan/vuln_web_probe.dart';
import 'package:dry_devil/modules/wifi_client/components/wifi_client_panel/cubit/wifi_client_cubit.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/connect_wifi_network/connect_wifi_network_use_case.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/connect_wifi_network/i_connect_wifi_network_use_case.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/disconnect_wifi/disconnect_wifi_use_case.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/disconnect_wifi/i_disconnect_wifi_use_case.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/forget_wifi_network/forget_wifi_network_use_case.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/forget_wifi_network/i_forget_wifi_network_use_case.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/load_wifi_status/i_load_wifi_status_use_case.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/load_wifi_status/load_wifi_status_use_case.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/read_wifi_profile_secret/i_read_wifi_profile_secret_use_case.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/read_wifi_profile_secret/read_wifi_profile_secret_use_case.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/scan_wifi_networks/i_scan_wifi_networks_use_case.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/scan_wifi_networks/scan_wifi_networks_use_case.dart';
import 'package:dry_devil/modules/wifi_client/repositories/wifi_client/i_wifi_client_repository.dart';
import 'package:dry_devil/modules/wifi_client/repositories/wifi_client/wifi_client_repository.dart';
import 'package:dry_devil/modules/wifi_client/services/wifi_client/i_wifi_client_service.dart';
import 'package:dry_devil/modules/wifi_client/services/wifi_client/wifi_client_service.dart';
import 'package:dry_devil/modules/wifi_hotspot/components/hotspot_panel/cubit/hotspot_cubit.dart';
import 'package:dry_devil/modules/wifi_hotspot/repositories/hotspot/hotspot_repository.dart';
import 'package:dry_devil/modules/wifi_hotspot/repositories/hotspot/i_hotspot_repository.dart';
import 'package:dry_devil/modules/wifi_hotspot/services/hotspot/hotspot_service.dart';
import 'package:dry_devil/modules/wifi_hotspot/services/hotspot/i_hotspot_service.dart';

/// Composition root. Registers every dependency in the service locator.
abstract final class IoCManager {
  static IInjector? _injector;

  static Future<void> registerDependencies({
    IInjector? injector,
    IAppLogger? logger,
    ILogFeed? logFeed,
    ISettingsStore? settingsStore,
  }) async {
    _injector = injector ?? Injector();
    final i = _injector!;
    final appLogger = logger ?? const NoopAppLogger();
    // The same sink feeds `TeeLogSink` (as an `ILogSink`) and the debug
    // console (as an `ILogFeed`), so the in-memory backlog is a single source.
    final feed = logFeed ?? InMemoryLogSink();
    final appSettingsStore = settingsStore ?? const HiveSettingsStore();

    i
      ..registerSingleton<ILogFeed>(feed)
      ..registerSingleton<IAppLogger>(appLogger)
      ..registerSingleton<IAppShutdownCoordinator>(AppShutdownCoordinator())
      ..registerLazySingleton<IAppLifecycle>(
        () => AppLifecycle(
          logger: i.resolve<IAppLogger>(),
          coordinator: i.resolve<IAppShutdownCoordinator>(),
        ),
      )
      ..registerLazySingleton<IProcessRunner>(
        () => LoggingProcessRunner(
          inner: ProcessRunner(),
          logger: i.resolve<IAppLogger>(),
        ),
      )
      ..registerLazySingleton<IMonitorModeLeaseStore>(
        RuntimeMonitorModeLeaseStore.new,
      )
      ..registerLazySingleton<IMonitorModeManager>(
        () => MonitorModeManager(
          processRunner: i.resolve<IProcessRunner>(),
          leaseStore: i.resolve<IMonitorModeLeaseStore>(),
          logger: i.resolve<IAppLogger>(),
        ),
      )
      ..registerLazySingleton<INmapXmlOutputFactory>(NmapXmlOutputFactory.new)
      ..registerLazySingleton<INmapHistoryStore>(
        () => const HiveNmapHistoryStore(),
      )
      ..registerLazySingleton<IHcxCaptureFiles>(HcxCaptureFiles.new)
      ..registerLazySingleton<IHandshakeHistoryStore>(
        () => const HiveHandshakeHistoryStore(),
      )
      ..registerLazySingleton<IHandshakeParser>(() => const HandshakeParser())
      ..registerLazySingleton<ISystemInfoSource>(
        () => SystemInfoSource(processRunner: i.resolve<IProcessRunner>()),
      )
      ..registerLazySingleton<ISystemInfoRepository>(
        () => SystemInfoRepository(
          source: i.resolve<ISystemInfoSource>(),
          logger: i.resolve<IAppLogger>(),
        ),
      )
      ..registerLazySingleton<ISystemInfoService>(
        () => SystemInfoService(repository: i.resolve<ISystemInfoRepository>()),
      )
      ..registerFactory<SystemInfoCubit>(
        () => SystemInfoCubit(service: i.resolve<ISystemInfoService>()),
      )
      ..registerLazySingleton<INmapCommandBuilder>(
        () => const NmapCommandBuilder(),
      )
      ..registerLazySingleton<INmapReportParser>(() => const NmapReportParser())
      ..registerLazySingleton<INmapRepository>(
        () => NmapRepository(
          processRunner: i.resolve<IProcessRunner>(),
          xmlOutputFactory: i.resolve<INmapXmlOutputFactory>(),
          logger: i.resolve<IAppLogger>(),
        ),
      )
      ..registerLazySingleton<INmapHistoryRepository>(
        () => NmapHistoryRepository(
          store: i.resolve<INmapHistoryStore>(),
          logger: i.resolve<IAppLogger>(),
        ),
      )
      ..registerLazySingleton<INmapService>(
        () => NmapService(repository: i.resolve<INmapRepository>()),
      )
      ..registerLazySingleton<INmapHistoryService>(
        () =>
            NmapHistoryService(repository: i.resolve<INmapHistoryRepository>()),
      )
      ..registerLazySingleton<INmapRunService>(
        () => NmapRunService(
          service: i.resolve<INmapService>(),
          reportParser: i.resolve<INmapReportParser>(),
          historyService: i.resolve<INmapHistoryService>(),
        ),
      )
      ..registerLazySingleton<UiScreenRegistry>(
        () => UiScreenRegistry.remoteUi(
          nmap: NmapUiScreen(
            builder: i.resolve<INmapCommandBuilder>(),
            runService: i.resolve<INmapRunService>(),
          ),
          history: HistoryUiScreen(
            nmapHistory: i.resolve<INmapHistoryService>(),
            handshakeHistory: i.resolve<IHandshakeHistoryService>(),
          ),
          handshake: HandshakeUiScreen(
            service: i.resolve<IHandshakeService>(),
            parser: i.resolve<IHandshakeParser>(),
            history: i.resolve<IHandshakeHistoryService>(),
          ),
          bettercap: BettercapUiScreen(
            engine: i.resolve<IBettercapEngineService>(),
            plan: i.resolve<IBettercapPlanService>(),
            history: i.resolve<IBettercapHistoryService>(),
          ),
          dos: DosUiScreen(
            service: i.resolve<IDosService>(),
            catalog: i.resolve<DosTechniqueCatalog>(),
          ),
          settings: SettingsUiScreen(
            service: i.resolve<IFieldControlService>(),
          ),
          sharing: SharingUiScreen(
            exportBundle: i.resolve<IExportBundleUseCase>(),
            importBundle: i.resolve<IImportBundleUseCase>(),
            listIncoming: i.resolve<IListIncomingBundlesUseCase>(),
            listBundles: i.resolve<IListBundlesUseCase>(),
            listResults: i.resolve<IListCrackedNetworksUseCase>(),
            addPeer: i.resolve<IAddPeerUseCase>(),
            listPeers: i.resolve<IListPeersUseCase>(),
            removePeer: i.resolve<IRemovePeerUseCase>(),
            pingPeer: i.resolve<IPingPeerUseCase>(),
            sendBundle: i.resolve<ISendBundleUseCase>(),
            listRemoteBundles: i.resolve<IListRemoteBundlesUseCase>(),
            fetchBundle: i.resolve<IFetchBundleUseCase>(),
            handshakes: i.resolve<IHandshakeHistoryService>(),
            hashcat: i.resolve<IHashcatService>(),
          ),
          wifi: WifiUiScreen(
            scanNetworks: i.resolve<IScanWifiNetworksUseCase>(),
            loadStatus: i.resolve<ILoadWifiStatusUseCase>(),
            connect: i.resolve<IConnectWifiNetworkUseCase>(),
            disconnect: i.resolve<IDisconnectWifiUseCase>(),
            forget: i.resolve<IForgetWifiNetworkUseCase>(),
          ),
          trustedDevices: TrustedDevicesUiScreen(
            client: i.resolve<TrustedDevicesClient>(),
            loadStatus: i.resolve<ILoadWifiStatusUseCase>(),
            readProfileSecret: i.resolve<IReadWifiProfileSecretUseCase>(),
          ),
        ),
      )
      ..registerLazySingleton<IRemoteUiService>(
        () => RemoteUiService(registry: i.resolve<UiScreenRegistry>()),
      )
      ..registerLazySingleton<IOperationUiBus>(OperationUiBus.new)
      ..registerLazySingleton<IOperationRegistry>(
        () => OperationRegistry([
          NmapScanOperation(
            runService: i.resolve<INmapRunService>(),
            commandBuilder: i.resolve<INmapCommandBuilder>(),
          ),
          SystemPingOperation(i.resolve<IProcessRunner>()),
          FieldDataPortOperation(i.resolve<IFieldControlService>()),
          WifiScanOperation(i.resolve<IScanWifiNetworksUseCase>()),
          WifiStatusOperation(i.resolve<ILoadWifiStatusUseCase>()),
          WifiConnectOperation(i.resolve<IConnectWifiNetworkUseCase>()),
          WifiDisconnectOperation(i.resolve<IDisconnectWifiUseCase>()),
          WifiForgetOperation(i.resolve<IForgetWifiNetworkUseCase>()),
          DosCapabilitiesOperation(
            i.resolve<IDosService>(),
            i.resolve<DosTechniqueCatalog>(),
          ),
          DosStartOperation(
            i.resolve<IDosService>(),
            i.resolve<DosTechniqueCatalog>(),
          ),
          DosStopOperation(i.resolve<IDosService>()),
          DosHistoryOperation(i.resolve<IDosService>()),
          ...i.resolve<SharingGraph>().operations,
          ...trustedDevicesOperations(i.resolve<TrustedDevicesClient>()),
        ]),
      )
      ..registerLazySingleton<IControlServer>(
        () => ControlServer(
          codec: const NdjsonCodec(),
          registry: i.resolve<IOperationRegistry>(),
          uiBus: i.resolve<IOperationUiBus>(),
          input: StartControlServerInput(),
          remoteUi: i.resolve<IRemoteUiService>(),
          artifacts: i.resolve<SharingGraph>().artifacts,
          trustGate: i.resolve<IControlTrustGate>(),
        ),
      )
      ..registerLazySingleton<ITlsCertificateProvider>(
        () =>
            TlsCertificateProvider(processRunner: i.resolve<IProcessRunner>()),
      )
      ..registerLazySingleton<IControlHttpServer>(
        () => ControlHttpServer(
          codec: const NdjsonCodec(),
          registry: i.resolve<IOperationRegistry>(),
          uiBus: i.resolve<IOperationUiBus>(),
          tlsProvider: i.resolve<ITlsCertificateProvider>(),
          remoteUi: i.resolve<IRemoteUiService>(),
          artifacts: i.resolve<SharingGraph>().artifacts,
          trustGate: i.resolve<IControlTrustGate>(),
        ),
      )
      ..registerFactory<NmapCubit>(
        () => NmapCubit(
          service: i.resolve<INmapService>(),
          builder: i.resolve<INmapCommandBuilder>(),
          reportParser: i.resolve<INmapReportParser>(),
          historyService: i.resolve<INmapHistoryService>(),
          systemInfoService: i.resolve<ISystemInfoService>(),
        ),
      )
      ..registerFactory<NmapHistoryCubit>(
        () => NmapHistoryCubit(service: i.resolve<INmapHistoryService>()),
      )
      ..registerLazySingleton<IVulnerabilityScanStore>(
        () => const HiveVulnerabilityScanStore(),
      )
      ..registerLazySingleton<IVulnToolProbe>(
        () => VulnToolProbe(processRunner: i.resolve<IProcessRunner>()),
      )
      ..registerLazySingleton<IVulnCommandBuilder>(
        () => const VulnCommandBuilder(),
      )
      ..registerLazySingleton<IMsfRcOutput>(() => const MsfRcOutput())
      ..registerLazySingleton<INseScriptIndex>(() => NseScriptIndex())
      ..registerLazySingleton<IMsfSearch>(
        () => MsfSearch(processRunner: i.resolve<IProcessRunner>()),
      )
      ..registerLazySingleton<IVulnerabilityHistoryRepository>(
        () => VulnerabilityHistoryRepository(
          store: i.resolve<IVulnerabilityScanStore>(),
          logger: i.resolve<IAppLogger>(),
        ),
      )
      ..registerLazySingleton<IVulnScanRepository>(
        () => VulnScanRepository(
          processRunner: i.resolve<IProcessRunner>(),
          xmlOutputFactory: i.resolve<INmapXmlOutputFactory>(),
          toolProbe: i.resolve<IVulnToolProbe>(),
          logger: i.resolve<IAppLogger>(),
        ),
      )
      ..registerLazySingleton<IExploitRepository>(
        () => ExploitRepository(
          processRunner: i.resolve<IProcessRunner>(),
          toolProbe: i.resolve<IVulnToolProbe>(),
          rcOutput: i.resolve<IMsfRcOutput>(),
          nseScriptIndex: i.resolve<INseScriptIndex>(),
          msfSearch: i.resolve<IMsfSearch>(),
          logger: i.resolve<IAppLogger>(),
        ),
      )
      ..registerLazySingleton<IOpenVasEndpointSource>(
        () => OpenVasEndpointSource(store: i.resolve<ISettingsStore>()),
      )
      ..registerLazySingleton<IGvmBridgeClient>(() => GvmBridgeClient())
      ..registerLazySingleton<IDockerComposeRuntime>(
        () => DockerComposeRuntime(processRunner: i.resolve<IProcessRunner>()),
      )
      ..registerLazySingleton<IOpenVasRequirementsProbe>(
        () => OpenVasRequirementsProbe(
          processRunner: i.resolve<IProcessRunner>(),
        ),
      )
      ..registerLazySingleton<IGvmServerDiscovery>(
        () => GvmServerDiscovery(
          interfacesSource: i.resolve<INetworkInterfacesSource>(),
          client: i.resolve<IGvmBridgeClient>(),
        ),
      )
      ..registerLazySingleton<OpenVasDetectionRunner>(
        () => OpenVasDetectionRunner(client: i.resolve<IGvmBridgeClient>()),
      )
      ..registerLazySingleton<VulnOutputParser>(
        () => VulnOutputParser(nmapParser: i.resolve<INmapReportParser>()),
      )
      ..registerLazySingleton<VulnCliStepRunner>(
        () => VulnCliStepRunner(
          processRunner: i.resolve<IProcessRunner>(),
          commandBuilder: i.resolve<IVulnCommandBuilder>(),
          parser: i.resolve<VulnOutputParser>(),
        ),
      )
      ..registerLazySingleton<VulnWebProbe>(() => const VulnWebProbe())
      ..registerLazySingleton<IVulnScanService>(
        () => VulnScanService(
          repository: i.resolve<IVulnScanRepository>(),
          commandBuilder: i.resolve<IVulnCommandBuilder>(),
          reportParser: i.resolve<INmapReportParser>(),
          endpointSource: i.resolve<IOpenVasEndpointSource>(),
          bridgeClient: i.resolve<IGvmBridgeClient>(),
          openVasRunner: i.resolve<OpenVasDetectionRunner>(),
          cliRunner: i.resolve<VulnCliStepRunner>(),
          webProbe: i.resolve<VulnWebProbe>(),
        ),
      )
      ..registerLazySingleton<IOpenVasRuntimeService>(
        () => OpenVasRuntimeService(
          runtime: i.resolve<IDockerComposeRuntime>(),
          probe: i.resolve<IOpenVasRequirementsProbe>(),
          bridgeClient: i.resolve<IGvmBridgeClient>(),
          discovery: i.resolve<IGvmServerDiscovery>(),
          endpointSource: i.resolve<IOpenVasEndpointSource>(),
        ),
      )
      ..registerLazySingleton<IExploitCatalog>(() => const ExploitCatalog())
      ..registerLazySingleton<IExploitService>(
        () => ExploitService(
          repository: i.resolve<IExploitRepository>(),
          catalog: i.resolve<IExploitCatalog>(),
          toolProbe: i.resolve<IVulnToolProbe>(),
        ),
      )
      ..registerLazySingleton<IVulnerabilityHistoryService>(
        () => VulnerabilityHistoryService(
          repository: i.resolve<IVulnerabilityHistoryRepository>(),
        ),
      )
      ..registerFactory<VulnerabilitiesCubit>(
        () => VulnerabilitiesCubit(
          vulnScanService: i.resolve<IVulnScanService>(),
          exploitService: i.resolve<IExploitService>(),
          historyService: i.resolve<IVulnerabilityHistoryService>(),
        ),
      )
      ..registerFactory<OpenVasSettingsCubit>(
        () =>
            OpenVasSettingsCubit(service: i.resolve<IOpenVasRuntimeService>()),
      )
      ..registerLazySingleton<IPowerRepository>(
        () => PowerRepository(processRunner: i.resolve<IProcessRunner>()),
      )
      ..registerLazySingleton<IPowerService>(
        () => PowerService(
          repository: i.resolve<IPowerRepository>(),
          shutdownCoordinator: i.resolve<IAppShutdownCoordinator>(),
        ),
      )
      ..registerFactory<PowerCubit>(
        () => PowerCubit(service: i.resolve<IPowerService>()),
      )
      ..registerLazySingleton<IFieldControlRepository>(
        () =>
            FieldControlRepository(processRunner: i.resolve<IProcessRunner>()),
      )
      ..registerLazySingleton<IFieldControlService>(
        () => FieldControlService(
          repository: i.resolve<IFieldControlRepository>(),
        ),
      )
      ..registerFactory<FieldControlCubit>(
        () => FieldControlCubit(service: i.resolve<IFieldControlService>()),
      )
      ..registerLazySingleton<IBtShellRepository>(
        () => BtShellRepository(processRunner: i.resolve<IProcessRunner>()),
      )
      ..registerLazySingleton<IBtShellService>(
        () => BtShellService(repository: i.resolve<IBtShellRepository>()),
      )
      ..registerLazySingleton<IWifiClientRepository>(
        () => WifiClientRepository(processRunner: i.resolve<IProcessRunner>()),
      )
      ..registerLazySingleton<IWifiClientService>(
        () => WifiClientService(repository: i.resolve<IWifiClientRepository>()),
      )
      ..registerLazySingleton<IScanWifiNetworksUseCase>(
        () => ScanWifiNetworksUseCase(service: i.resolve<IWifiClientService>()),
      )
      ..registerLazySingleton<ILoadWifiStatusUseCase>(
        () => LoadWifiStatusUseCase(service: i.resolve<IWifiClientService>()),
      )
      ..registerLazySingleton<IReadWifiProfileSecretUseCase>(
        () => ReadWifiProfileSecretUseCase(
          service: i.resolve<IWifiClientService>(),
        ),
      )
      ..registerLazySingleton<IConnectWifiNetworkUseCase>(
        () => ConnectWifiNetworkUseCase(
          service: i.resolve<IWifiClientService>(),
          monitorModeManager: i.resolve<IMonitorModeManager>(),
        ),
      )
      ..registerLazySingleton<IDisconnectWifiUseCase>(
        () => DisconnectWifiUseCase(service: i.resolve<IWifiClientService>()),
      )
      ..registerLazySingleton<IForgetWifiNetworkUseCase>(
        () =>
            ForgetWifiNetworkUseCase(service: i.resolve<IWifiClientService>()),
      )
      ..registerFactory<WifiClientCubit>(
        () => WifiClientCubit(
          scanNetworks: i.resolve<IScanWifiNetworksUseCase>(),
          loadStatus: i.resolve<ILoadWifiStatusUseCase>(),
          connectNetwork: i.resolve<IConnectWifiNetworkUseCase>(),
          disconnectWifi: i.resolve<IDisconnectWifiUseCase>(),
          forgetNetwork: i.resolve<IForgetWifiNetworkUseCase>(),
        ),
      )
      ..registerSingleton<ITokenGenerator>(const TokenGenerator())
      ..registerLazySingleton<IHotspotStore>(() => const HiveHotspotStore())
      ..registerLazySingleton<IHotspotCredentialsGenerator>(
        HotspotCredentialsGenerator.new,
      )
      ..registerLazySingleton<IHotspotRuntimeFile>(HotspotRuntimeFile.new)
      ..registerLazySingleton<IHotspotRepository>(
        () => HotspotRepository(
          store: i.resolve<IHotspotStore>(),
          processRunner: i.resolve<IProcessRunner>(),
          runtimeFile: i.resolve<IHotspotRuntimeFile>(),
        ),
      )
      ..registerLazySingleton<IHotspotService>(
        () => HotspotService(
          repository: i.resolve<IHotspotRepository>(),
          credentialsGenerator: i.resolve<IHotspotCredentialsGenerator>(),
        ),
      )
      ..registerFactory<HotspotCubit>(
        () => HotspotCubit(service: i.resolve<IHotspotService>()),
      )
      ..registerLazySingleton<IRemoteAccessDaemon>(
        () => RemoteAccessDaemon(processRunner: i.resolve<IProcessRunner>()),
      )
      ..registerLazySingleton<ILocalAddressSource>(() => LocalAddressSource())
      ..registerLazySingleton<IRemoteAccessRepository>(
        () => RemoteAccessRepository(
          store: i.resolve<ISettingsStore>(),
          logger: i.resolve<IAppLogger>(),
        ),
      )
      ..registerLazySingleton<IRemoteAccessService>(
        () => RemoteAccessService(
          repository: i.resolve<IRemoteAccessRepository>(),
          tokenGenerator: i.resolve<ITokenGenerator>(),
        ),
      )
      ..registerFactory<RemoteControlCubit>(
        () => RemoteControlCubit(service: i.resolve<IBtShellService>()),
      )
      ..registerLazySingleton<IRemoteAccessRuntime>(
        () => RemoteAccessRuntime(
          remoteAccess: i.resolve<IRemoteAccessService>(),
          server: i.resolve<IControlHttpServer>(),
          tokenGenerator: i.resolve<ITokenGenerator>(),
          daemon: i.resolve<IRemoteAccessDaemon>(),
        ),
      )
      ..registerFactory<RemoteAccessCubit>(
        () => RemoteAccessCubit(
          runtime: i.resolve<IRemoteAccessRuntime>(),
          service: i.resolve<IRemoteAccessService>(),
          addressSource: i.resolve<ILocalAddressSource>(),
        ),
      )
      ..registerLazySingleton<IHandshakeRepository>(
        () => HandshakeRepository(
          processRunner: i.resolve<IProcessRunner>(),
          captureFiles: i.resolve<IHcxCaptureFiles>(),
          parser: i.resolve<IHandshakeParser>(),
          logger: i.resolve<IAppLogger>(),
        ),
      )
      ..registerLazySingleton<IHandshakeHistoryRepository>(
        () => HandshakeHistoryRepository(
          store: i.resolve<IHandshakeHistoryStore>(),
          logger: i.resolve<IAppLogger>(),
        ),
      )
      ..registerLazySingleton<IHandshakeService>(
        () => HandshakeService(repository: i.resolve<IHandshakeRepository>()),
      )
      ..registerLazySingleton<IHandshakeHistoryService>(
        () => HandshakeHistoryService(
          repository: i.resolve<IHandshakeHistoryRepository>(),
        ),
      )
      ..registerFactory<HandshakeCubit>(
        () => HandshakeCubit(
          service: i.resolve<IHandshakeService>(),
          historyService: i.resolve<IHandshakeHistoryService>(),
          parser: i.resolve<IHandshakeParser>(),
          networkActivityUseCase: i.resolve<ILoadNetworkActivityUseCase>(),
          logger: i.resolve<IAppLogger>(),
        ),
      )
      ..registerFactory<HandshakeHistoryCubit>(
        () => HandshakeHistoryCubit(
          service: i.resolve<IHandshakeHistoryService>(),
        ),
      )
      ..registerLazySingleton<IHashcatFiles>(() => const HashcatFiles())
      ..registerLazySingleton<IHashcatResources>(
        () => HashcatResources(files: i.resolve<IHashcatFiles>()),
      )
      ..registerLazySingleton<IHashcatJobStore>(
        () => const HiveHashcatJobStore(),
      )
      ..registerLazySingleton<IHashcatRepository>(
        () => HashcatRepository(
          processRunner: i.resolve<IProcessRunner>(),
          files: i.resolve<IHashcatFiles>(),
          resources: i.resolve<IHashcatResources>(),
          jobStore: i.resolve<IHashcatJobStore>(),
          logger: i.resolve<IAppLogger>(),
        ),
      )
      ..registerLazySingleton<IHashcatService>(
        () => HashcatService(
          repository: i.resolve<IHashcatRepository>(),
          systemInfo: i.resolve<ISystemInfoService>(),
        ),
      )
      ..registerLazySingleton<ILoadNetworkActivityUseCase>(
        () => LoadNetworkActivityUseCase(
          history: i.resolve<IHandshakeHistoryRepository>(),
          hashcatRepository: i.resolve<IHashcatRepository>(),
        ),
      )
      ..registerFactory<HashcatCubit>(
        () => HashcatCubit(
          service: i.resolve<IHashcatService>(),
          historyService: i.resolve<IHandshakeHistoryService>(),
        ),
      )
      ..registerFactory<HashcatCubitFactory>(
        () =>
            (seed) => HashcatCubit(
              service: i.resolve<IHashcatService>(),
              historyService: i.resolve<IHandshakeHistoryService>(),
              seed: seed,
            ),
      )
      ..registerLazySingleton<ISharingFiles>(SharingFiles.new)
      ..registerLazySingleton<IDeviceIdentity>(DeviceIdentity.new)
      ..registerLazySingleton<SharingGraph>(
        () => buildSharingGraph(
          files: i.resolve<ISharingFiles>(),
          identity: i.resolve<IDeviceIdentity>(),
          hcx: i.resolve<IHcxCaptureFiles>(),
          hashcatFiles: i.resolve<IHashcatFiles>(),
          handshakes: i.resolve<IHandshakeHistoryRepository>(),
          hashcat: i.resolve<IHashcatRepository>(),
          logger: i.resolve<IAppLogger>(),
        ),
      )
      ..registerLazySingleton<IArtifactTransferService>(
        () => i.resolve<SharingGraph>().artifacts,
      )
      ..registerLazySingleton<IPeerClientService>(
        () => i.resolve<SharingGraph>().peers,
      )
      ..registerLazySingleton<IExportBundleUseCase>(
        () => i.resolve<SharingGraph>().exportBundle,
      )
      ..registerLazySingleton<IImportBundleUseCase>(
        () => i.resolve<SharingGraph>().importBundle,
      )
      ..registerLazySingleton<IListIncomingBundlesUseCase>(
        () => i.resolve<SharingGraph>().listIncoming,
      )
      ..registerLazySingleton<IListBundlesUseCase>(
        () => i.resolve<SharingGraph>().listBundles,
      )
      ..registerLazySingleton<IListCrackedNetworksUseCase>(
        () => i.resolve<SharingGraph>().listResults,
      )
      ..registerLazySingleton<IAddPeerUseCase>(
        () => i.resolve<SharingGraph>().addPeer,
      )
      ..registerLazySingleton<IListPeersUseCase>(
        () => i.resolve<SharingGraph>().listPeers,
      )
      ..registerLazySingleton<IRemovePeerUseCase>(
        () => i.resolve<SharingGraph>().removePeer,
      )
      ..registerLazySingleton<IPingPeerUseCase>(
        () => i.resolve<SharingGraph>().pingPeer,
      )
      ..registerLazySingleton<ISendBundleUseCase>(
        () => i.resolve<SharingGraph>().sendBundle,
      )
      ..registerLazySingleton<IListRemoteBundlesUseCase>(
        () => i.resolve<SharingGraph>().listRemoteBundles,
      )
      ..registerLazySingleton<IFetchBundleUseCase>(
        () => i.resolve<SharingGraph>().fetchBundle,
      )
      ..registerFactory<SharingCubit>(
        () => SharingCubit(
          exportBundle: i.resolve<IExportBundleUseCase>(),
          importBundle: i.resolve<IImportBundleUseCase>(),
          listIncoming: i.resolve<IListIncomingBundlesUseCase>(),
          listBundles: i.resolve<IListBundlesUseCase>(),
          listResults: i.resolve<IListCrackedNetworksUseCase>(),
          addPeer: i.resolve<IAddPeerUseCase>(),
          listPeers: i.resolve<IListPeersUseCase>(),
          removePeer: i.resolve<IRemovePeerUseCase>(),
          pingPeer: i.resolve<IPingPeerUseCase>(),
          sendBundle: i.resolve<ISendBundleUseCase>(),
          listRemoteBundles: i.resolve<IListRemoteBundlesUseCase>(),
          fetchBundle: i.resolve<IFetchBundleUseCase>(),
          history: i.resolve<IHandshakeHistoryService>(),
          hashcat: i.resolve<IHashcatService>(),
        ),
      )
      ..registerLazySingleton<IBettercapStore>(() => const HiveBettercapStore())
      ..registerLazySingleton<IBettercapApiClientFactory>(
        () => const BettercapApiClientFactory(),
      )
      ..registerLazySingleton<ICapletStore>(() => BettercapCapletStore())
      ..registerLazySingleton<IPortAllocator>(() => BettercapPortAllocator())
      ..registerLazySingleton<IPortProbe>(() => const BettercapPortProbe())
      ..registerLazySingleton<INetworkInterfacesSource>(
        () => BettercapNetworkInterfacesSource(
          processRunner: i.resolve<IProcessRunner>(),
        ),
      )
      ..registerLazySingleton<IBettercapEventExporter>(
        () => BettercapEventExporter(),
      )
      ..registerLazySingleton<IBettercapHistoryRepository>(
        () => BettercapHistoryRepository(
          store: i.resolve<IBettercapStore>(),
          logger: i.resolve<IAppLogger>(),
        ),
      )
      ..registerLazySingleton<IBettercapRunRecorder>(
        () => BettercapRunRecorder(
          repository: i.resolve<IBettercapHistoryRepository>(),
          logger: i.resolve<IAppLogger>(),
        ),
      )
      ..registerLazySingleton<IBettercapSettingsRepository>(
        () => BettercapSettingsRepository(
          store: i.resolve<IBettercapStore>(),
          logger: i.resolve<IAppLogger>(),
        ),
      )
      ..registerLazySingleton<IBettercapEngineRepository>(
        () => BettercapEngineRepository(
          processRunner: i.resolve<IProcessRunner>(),
          apiClientFactory: i.resolve<IBettercapApiClientFactory>(),
          eventChannelFactory: BettercapEventChannel.new,
          capletStore: i.resolve<ICapletStore>(),
          portAllocator: i.resolve<IPortAllocator>(),
          interfacesSource: i.resolve<INetworkInterfacesSource>(),
          shutdownCoordinator: i.resolve<IAppShutdownCoordinator>(),
          eventExporter: i.resolve<IBettercapEventExporter>(),
          runRecorder: i.resolve<IBettercapRunRecorder>(),
        ),
      )
      ..registerLazySingleton<IBettercapEngineService>(
        () => BettercapEngineService(
          repository: i.resolve<IBettercapEngineRepository>(),
          interfacesSource: i.resolve<INetworkInterfacesSource>(),
        ),
      )
      ..registerLazySingleton<IBettercapPlanService>(
        () => BettercapPlanService(
          engineRepository: i.resolve<IBettercapEngineRepository>(),
          settingsRepository: i.resolve<IBettercapSettingsRepository>(),
        ),
      )
      ..registerLazySingleton<IBettercapHistoryService>(
        () => BettercapHistoryService(
          repository: i.resolve<IBettercapHistoryRepository>(),
        ),
      )
      ..registerLazySingleton<IBettercapNmapAssistService>(
        () => BettercapNmapAssistService(
          commandBuilder: i.resolve<INmapCommandBuilder>(),
          nmapService: i.resolve<INmapService>(),
          reportParser: i.resolve<INmapReportParser>(),
        ),
      )
      ..registerLazySingleton<IRouterGatewaySource>(
        () => RouterGatewaySource(processRunner: i.resolve<IProcessRunner>()),
      )
      ..registerLazySingleton<IRouterBrowserAudit>(
        () => ChromedriverBrowserAudit(
          processRunner: i.resolve<IProcessRunner>(),
        ),
      )
      ..registerLazySingleton<IRouterAdminProbe>(
        () => RouterAdminProbe(browser: i.resolve<IRouterBrowserAudit>()),
      )
      ..registerLazySingleton<IRouterWordlistDownloader>(
        () => RouterWordlistDownloader(files: i.resolve<IHashcatFiles>()),
      )
      ..registerLazySingleton<IRouterToolDetector>(
        () => RouterToolDetector(processRunner: i.resolve<IProcessRunner>()),
      )
      ..registerLazySingleton<IRouterCliAudit>(
        () => RouterCliAudit(processRunner: i.resolve<IProcessRunner>()),
      )
      ..registerLazySingleton<RouterWordlistService>(
        () => RouterWordlistService(
          resources: i.resolve<IHashcatResources>(),
          downloader: i.resolve<IRouterWordlistDownloader>(),
          files: i.resolve<IHashcatFiles>(),
        ),
      )
      ..registerLazySingleton<IRouterAuditRepository>(
        () => RouterAuditRepository(
          gatewaySource: i.resolve<IRouterGatewaySource>(),
          probe: i.resolve<IRouterAdminProbe>(),
        ),
      )
      ..registerLazySingleton<IRouterAuditService>(
        () => RouterAuditService(
          repository: i.resolve<IRouterAuditRepository>(),
          toolDetector: i.resolve<IRouterToolDetector>(),
          cliAudit: i.resolve<IRouterCliAudit>(),
        ),
      )
      ..registerFactory<RouterAuditCubit>(
        () => RouterAuditCubit(
          service: i.resolve<IRouterAuditService>(),
          wordlistService: i.resolve<RouterWordlistService>(),
        ),
      )
      ..registerFactory<BettercapCubit>(
        () => BettercapCubit(
          engineService: i.resolve<IBettercapEngineService>(),
          planService: i.resolve<IBettercapPlanService>(),
          historyService: i.resolve<IBettercapHistoryService>(),
          portProbe: i.resolve<IPortProbe>(),
          settingsService: i.resolve<ISettingsService>(),
          nmapAssistService: i.resolve<IBettercapNmapAssistService>(),
        ),
      )
      ..registerLazySingleton<IDosToolProbe>(
        () => DosToolProbe(
          processRunner: i.resolve<IProcessRunner>(),
          logger: i.resolve<IAppLogger>(),
        ),
      )
      ..registerLazySingleton<IDosRepository>(
        () => DosRepository(
          probe: i.resolve<IDosToolProbe>(),
          processRunner: i.resolve<IProcessRunner>(),
          logger: i.resolve<IAppLogger>(),
        ),
      )
      ..registerLazySingleton<IDosHistoryStore>(
        () => const HiveDosHistoryStore(),
      )
      ..registerLazySingleton<IDosHistoryRepository>(
        () => DosHistoryRepository(
          store: i.resolve<IDosHistoryStore>(),
          logger: i.resolve<IAppLogger>(),
        ),
      )
      ..registerLazySingleton<DosProcessSupervisor>(() {
        final supervisor = DosProcessSupervisor(
          repository: i.resolve<IDosRepository>(),
          logger: i.resolve<IAppLogger>(),
        );
        i.resolve<IAppShutdownCoordinator>().register(supervisor.dispose);
        return supervisor;
      })
      ..registerLazySingleton<DosTechniqueCatalog>(
        () => const DosTechniqueCatalog(),
      )
      ..registerLazySingleton<IDosService>(
        () => DosService(
          repository: i.resolve<IDosRepository>(),
          historyRepository: i.resolve<IDosHistoryRepository>(),
          catalog: i.resolve<DosTechniqueCatalog>(),
          supervisor: i.resolve<DosProcessSupervisor>(),
          monitorModeManager: i.resolve<IMonitorModeManager>(),
          logger: i.resolve<IAppLogger>(),
        ),
      )
      ..registerFactory<DosCubit>(
        () => DosCubit(
          service: i.resolve<IDosService>(),
          catalog: i.resolve<DosTechniqueCatalog>(),
          systemInfo: i.resolve<ISystemInfoService>(),
        ),
      )
      ..registerLazySingleton<ISoftwareRepository>(
        () => SoftwareRepository(
          processRunner: i.resolve<IProcessRunner>(),
          logger: i.resolve<IAppLogger>(),
        ),
      )
      ..registerLazySingleton<IAuditToolInstaller>(
        () => AuditToolInstaller(
          processRunner: i.resolve<IProcessRunner>(),
          logger: i.resolve<IAppLogger>(),
        ),
      )
      ..registerLazySingleton<ISoftwareService>(
        () => SoftwareService(
          repository: i.resolve<ISoftwareRepository>(),
          routerToolDetector: i.resolve<IRouterToolDetector>(),
          auditToolInstaller: i.resolve<IAuditToolInstaller>(),
        ),
      )
      ..registerLazySingleton<IDebugEventsRepository>(
        () => DebugEventsRepository(feed: i.resolve<ILogFeed>()),
      )
      ..registerLazySingleton<IDebugHttpService>(
        () => DebugHttpService(
          repository: i.resolve<IDebugEventsRepository>(),
          logger: i.resolve<IAppLogger>(),
        ),
      )
      ..registerFactory<SoftwareRequirementsCubit>(
        () => SoftwareRequirementsCubit(service: i.resolve<ISoftwareService>()),
      )
      ..registerFactory<AppShellCubit>(
        () => AppShellCubit(appLifecycle: i.resolve<IAppLifecycle>()),
      )
      ..registerSingleton<ISettingsStore>(appSettingsStore)
      ..registerLazySingleton<IDirectoryBrowser>(() => const DirectoryBrowser())
      ..registerLazySingleton<ISettingsRepository>(
        () => SettingsRepository(
          store: i.resolve<ISettingsStore>(),
          logger: i.resolve<IAppLogger>(),
        ),
      )
      ..registerLazySingleton<ISettingsService>(
        () => SettingsService(
          repository: i.resolve<ISettingsRepository>(),
          directoryBrowser: i.resolve<IDirectoryBrowser>(),
        ),
      )
      ..registerFactory<SettingsCubit>(
        () => SettingsCubit(
          service: i.resolve<ISettingsService>(),
          lifecycle: i.resolve<IAppLifecycle>(),
        ),
      )
      ..registerLazySingleton<TrustedIdentityBundle>(
        () => buildTrustedIdentityBundle(
          rootPathResolver: DeviceIdentity.appDataRootPath,
        ),
      )
      ..registerLazySingleton<ICryptoEngine>(
        () => i.resolve<TrustedIdentityBundle>().crypto,
      )
      ..registerLazySingleton<IIdentityStore>(
        () => i.resolve<TrustedIdentityBundle>().store,
      )
      ..registerLazySingleton<ITrustedIdentityService>(
        () => i.resolve<TrustedIdentityBundle>().service,
      )
      ..registerFactory<TrustedDevicesCubit>(
        () => TrustedDevicesCubit(
          client: i.resolve<TrustedDevicesClient>(),
          loadWifiStatus: i.resolve<ILoadWifiStatusUseCase>(),
          readWifiProfileSecret: i.resolve<IReadWifiProfileSecretUseCase>(),
        ),
      );

    // La raíz real depende de `path_provider`, así que se resuelve después de
    // registrar el resto del locator. El bundle y el cliente local comparten
    // esa raíz y, por lo tanto, el token de administración del servidor.
    const trustedDevicesPort = 8768;
    final appDataRoot = await DeviceIdentity.appDataRootPath();
    i
      ..registerLazySingleton<ITrustedDevicesRepository>(
        () => TrustedDevicesRepository(
          store: const HiveTrustedDevicesStore(),
          logger: appLogger,
        ),
      )
      ..registerLazySingleton<IControlTrustGate>(
        () => ControlTrustGate(
          identity: i.resolve<ITrustedIdentityService>(),
          devices: i.resolve<ITrustedDevicesRepository>(),
          logger: i.resolve<IAppLogger>(),
        ),
      )
      ..registerLazySingleton<TrustedDevicesBundle>(
        () => buildTrustedDevicesBundle(
          identity: i.resolve<ITrustedIdentityService>(),
          crypto: i.resolve<ICryptoEngine>(),
          store: const HiveTrustedDevicesStore(),
          repository: i.resolve<ITrustedDevicesRepository>(),
          provisioningApplier: ApplyTrustProvisioningUseCase(
            connectWifi: i.resolve<IConnectWifiNetworkUseCase>(),
            devices: i.resolve<ITrustedDevicesRepository>(),
          ),
          rootPath: appDataRoot,
          port: trustedDevicesPort,
          logger: appLogger,
        ),
      )
      ..registerLazySingleton<TrustedDevicesClient>(
        () => TrustedDevicesClient(
          api: TrustHttpApi(logger: appLogger),
          longRunningApi: TrustHttpApi(
            timeout: const Duration(seconds: 30),
            logger: appLogger,
          ),
          adminTokens: i.resolve<TrustedDevicesBundle>().adminTokens,
          baseUri: Uri.parse('http://127.0.0.1:$trustedDevicesPort'),
          logger: appLogger,
        ),
      );
  }

  /// Clears the registered injector. Intended for tests and re-initialization.
  static void reset() {
    _injector = null;
  }

  /// Whether [T] is registered, without resolving it.
  ///
  /// The boot uses this to skip optional recoveries when a test or an
  /// alternate composition provides a minimal locator.
  static bool isRegistered<T extends Object>() {
    return _injector?.isRegistered<T>() ?? false;
  }

  static T get<T extends Object>() {
    final injector = _injector;
    if (injector == null) {
      throw StateError(
        'IoCManager no está registrado. Llama a registerDependencies() primero.',
      );
    }
    return injector.resolve<T>();
  }
}
