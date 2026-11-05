import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'package:dry_devil/application/theme/app_theme.dart';

/// Generic QR code surface for the kiosk design system.
///
/// The light background and dark modules keep the code readable on the LCD
/// while the surrounding UI stays dark. Business payloads are built by the
/// caller; this widget only renders [data].
final class DdQrCode extends StatelessWidget {
  const DdQrCode({
    super.key,
    required this.data,
    this.size = 180,
    this.backgroundColor,
    this.foregroundColor,
    this.semanticLabel,
  });

  final String data;
  final double size;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final foreground = foregroundColor ?? AppColors.background;

    return QrImageView(
      data: data,
      size: size,
      backgroundColor: backgroundColor ?? Colors.white,
      errorCorrectionLevel: QrErrorCorrectLevel.M,
      padding: const EdgeInsets.all(8),
      semanticsLabel: semanticLabel ?? 'Código QR',
      eyeStyle: QrEyeStyle(eyeShape: QrEyeShape.square, color: foreground),
      dataModuleStyle: QrDataModuleStyle(
        dataModuleShape: QrDataModuleShape.square,
        color: foreground,
      ),
    );
  }
}
