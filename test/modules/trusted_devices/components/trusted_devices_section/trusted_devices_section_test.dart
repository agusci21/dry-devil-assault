// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_scroll_area.dart';
import 'package:dry_devil/integrations/crypto/crypto_engine.dart';
import 'package:dry_devil/modules/trusted_devices/components/trusted_devices_section/cubit/trusted_devices_cubit.dart';
import 'package:dry_devil/modules/trusted_devices/components/trusted_devices_section/cubit/trusted_devices_state.dart';
import 'package:dry_devil/modules/trusted_devices/components/trusted_devices_section/trusted_devices_section.dart';
import 'package:dry_devil/modules/trusted_devices/domain/usecases/trusted_devices_client/trusted_devices_client.dart';
import 'package:dry_devil/modules/trusted_devices/entities/bt_peer.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trust_transport_info.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_device.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_admin_token/trust_admin_token_store.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_http/trust_http_api.dart';

import '../../../../test_helpers.dart';

/// Cubit real con un cliente inalcanzable. El test inyecta el estado con
/// `emit`, así no depende de la red ni del daemon.
TrustedDevicesCubit _buildCubit() {
  final client = TrustedDevicesClient(
    api: const TrustHttpApi(timeout: Duration(milliseconds: 200)),
    adminTokens: TrustAdminTokenStore(
      rootPath: '/tmp/opencode/trust-section-test',
      crypto: CryptoEngine(),
    ),
    baseUri: Uri.parse('http://127.0.0.1:1'),
  );
  return TrustedDevicesCubit(
    client: client,
    pollInterval: const Duration(hours: 1),
  );
}

const _transportInfo = TrustTransportInfo(
  httpPort: 8768,
  bluetoothAddress: 'B8:27:EB:02:09:92',
  bluetoothChannel: 2,
  bluetoothBridge: true,
);

void main() {
  testWidgets(
    'la fila Buscar de Bluetooth no desborda el layout a 480x320',
    (tester) async {
      final semantics = tester.ensureSemantics();
      setViewport(tester, const Size(480, 320));
      final cubit = _buildCubit();
      // `load()` sale temprano si el cubit está ocupado. Así el post-frame de
      // la sección no arranca el sondeo HTTP y el test controla el estado.
      // ignore: invalid_use_of_protected_member
      cubit.emit(const TrustedDevicesState(busy: true));

      await tester.pumpWidget(
        wrap(
          DdScrollArea(
            hideControlsWhenNotScrollable: true,
            buttonSize: 40,
            padding: const EdgeInsets.all(DdSpacing.sm),
            child: TrustedDevicesSection(cubit: cubit),
          ),
        ),
      );
      await tester.pump();

      // `DdButton` usa un `Expanded` interno: como hijo directo de un `Row`
      // necesita ancho acotado. Sin eso, el layout lanza
      // «non-zero flex but incoming width constraints are unbounded» y el
      // árbol de semántica queda corrupto (`parentDataDirty`).
      // ignore: invalid_use_of_protected_member
      cubit.emit(
        const TrustedDevicesState(
          loaded: true,
          daemonAvailable: true,
          transport: TrustTransport.bluetooth,
          transportInfo: _transportInfo,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(tester.takeException(), isNull);
      expect(find.text('Buscar'), findsOneWidget);
      expect(find.text('Dispositivos Bluetooth'), findsOneWidget);

      // ignore: invalid_use_of_protected_member
      cubit.emit(
        const TrustedDevicesState(
          loaded: true,
          daemonAvailable: true,
          transport: TrustTransport.bluetooth,
          transportInfo: _transportInfo,
          bluetoothPeers: <BtPeer>[
            BtPeer(address: 'AA:BB:CC:DD:EE:01', name: 'Equipo 1'),
            BtPeer(address: 'AA:BB:CC:DD:EE:02', name: 'Equipo 2', paired: true),
            BtPeer(
              address: 'AA:BB:CC:DD:EE:03',
              name: 'Equipo 3',
              connected: true,
            ),
          ],
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(tester.takeException(), isNull);
      expect(find.textContaining('AA:BB:CC:DD:EE:01'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      semantics.dispose();
      await cubit.close();
    },
  );
}
