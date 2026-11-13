// SPDX-License-Identifier: AGPL-3.0-or-later

// Reexporta el traductor de errores del feature DoS.
//
// Vive en `entities/` (Dart puro) para que la UI local y la SDUI compartan el
// mismo texto; este archivo conserva el import histórico del panel.
export 'package:dry_devil/modules/dos/entities/dos_error_text.dart';
