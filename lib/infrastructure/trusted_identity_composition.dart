// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:dry_devil/core/constants/app_constants.dart';
import 'package:dry_devil/integrations/crypto/crypto_engine.dart';
import 'package:dry_devil/integrations/crypto/i_crypto_engine.dart';
import 'package:dry_devil/integrations/identity/i_identity_store.dart';
import 'package:dry_devil/integrations/identity/identity_file_store.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/i_trusted_identity_service.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/trusted_identity_service.dart';

/// Dependencias de identidad de confianza listas para un composition root.
final class TrustedIdentityBundle {
  const TrustedIdentityBundle({
    required this.crypto,
    required this.store,
    required this.service,
  });

  final ICryptoEngine crypto;
  final IIdentityStore store;
  final ITrustedIdentityService service;
}

/// Arma la identidad local con una raíz resuelta de forma asíncrona.
///
/// La app Flutter usa `path_provider`; el daemon pasa una raíz fija. No hay
/// rutas de usuario hardcodeadas y la construcción no toca el disco (el
/// almacén es lazy). El nombre por defecto es el hostname legible del equipo.
TrustedIdentityBundle buildTrustedIdentityBundle({
  required Future<String> Function() rootPathResolver,
  String? deviceName,
}) {
  const crypto = CryptoEngine();
  final store = IdentityFileStore.resolved(
    rootPathResolver: rootPathResolver,
    crypto: crypto,
  );
  final service = TrustedIdentityService(
    store: store,
    crypto: crypto,
    name: _resolveDeviceName(deviceName),
  );
  return TrustedIdentityBundle(crypto: crypto, store: store, service: service);
}

/// Variante para raíces ya resueltas (daemon headless).
TrustedIdentityBundle buildTrustedIdentityBundleForRoot({
  required String rootPath,
  String? deviceName,
}) => buildTrustedIdentityBundle(
  rootPathResolver: () async => rootPath,
  deviceName: deviceName,
);

String _resolveDeviceName(String? deviceName) {
  final explicit = deviceName?.trim();
  if (explicit != null && explicit.isNotEmpty) return explicit;
  try {
    final host = Platform.localHostname.trim();
    if (host.isNotEmpty) return host;
  } on Object {
    // Sin hostname disponible: se usa el nombre de la aplicación.
  }
  return AppConstants.appName;
}
