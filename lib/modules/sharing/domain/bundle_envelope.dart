/// Contenedor `.ddshare` (envelope `DDSE`, versión 1).
///
/// Este archivo es **puro**: solo bytes y enteros. No abre archivos, no toca el
/// sistema de archivos y no conoce `archive` ni `cryptography`. El servicio de
/// paquetes (`services/bundle/`) es quien escribe/lee y cifra.
///
/// Formato exacto en `docs/features/sharing/format.md`:
///
/// ```text
/// 0   4  magic "DDSE"
/// 4   1  version = 1
/// 5   1  flags (bit0 = cifrado AES-256-GCM)
/// 6   1  kdf (0 = ninguno, 1 = PBKDF2-SHA256)
/// 7   4  iterations (uint32 BE)
/// 11 16  salt
/// 27 12  nonceBase
/// 39  8  cipherLength (uint64 BE)
/// ```
library;

import 'dart:typed_data';

/// Cabecera de 47 bytes del envelope `DDSE`.
final class BundleEnvelopeHeader {
  BundleEnvelopeHeader({
    required this.flags,
    required this.kdf,
    required this.iterations,
    required List<int> salt,
    required List<int> nonceBase,
    required this.cipherLength,
  }) : salt = Uint8List.fromList(salt),
       nonceBase = Uint8List.fromList(nonceBase);

  /// Envelope sin cifrar: el cuerpo es el ZIP tal cual.
  factory BundleEnvelopeHeader.plain({required int cipherLength}) {
    return BundleEnvelopeHeader(
      flags: 0,
      kdf: kdfNone,
      iterations: 0,
      salt: Uint8List(saltLength),
      nonceBase: Uint8List(nonceBaseLength),
      cipherLength: cipherLength,
    );
  }

  /// Envelope cifrado con PBKDF2-SHA256 + AES-256-GCM por chunks.
  factory BundleEnvelopeHeader.encrypted({
    required int cipherLength,
    required List<int> salt,
    required List<int> nonceBase,
  }) {
    return BundleEnvelopeHeader(
      flags: flagEncrypted,
      kdf: kdfPbkdf2Sha256,
      iterations: defaultIterations,
      salt: salt,
      nonceBase: nonceBase,
      cipherLength: cipherLength,
    );
  }

  static const int headerLength = 47;
  static const int version = 1;
  static const List<int> magic = [0x44, 0x44, 0x53, 0x45]; // 'DDSE'

  static const int flagEncrypted = 0x01;
  static const int kdfNone = 0;
  static const int kdfPbkdf2Sha256 = 1;
  static const int defaultIterations = 210000;

  /// Cota defensiva de iteraciones PBKDF2 de un paquete no confiable.
  static const int maxIterations = 2000000;

  static const int saltLength = 16;
  static const int nonceBaseLength = 12;
  static const int tagLength = 16;
  static const int frameLengthBytes = 4;

  /// Tamaño de chunk del cifrado (1 MiB).
  static const int chunkSize = 1 << 20;

  final int flags;
  final int kdf;
  final int iterations;
  final Uint8List salt;
  final Uint8List nonceBase;

  /// Longitud total del cuerpo que sigue a la cabecera, en bytes.
  final int cipherLength;

  bool get isEncrypted => flags & flagEncrypted != 0;

  /// Serializa la cabecera a sus 47 bytes exactos.
  Uint8List encode() {
    final bytes = Uint8List(headerLength);
    bytes.setRange(0, 4, magic);
    bytes[4] = version;
    bytes[5] = flags;
    bytes[6] = kdf;
    final data = ByteData.sublistView(bytes);
    data.setUint32(7, iterations, Endian.big);
    bytes.setRange(11, 27, salt);
    bytes.setRange(27, 39, nonceBase);
    data.setUint32(39, (cipherLength >> 32) & 0xffffffff, Endian.big);
    data.setUint32(43, cipherLength & 0xffffffff, Endian.big);
    return bytes;
  }

  /// Nonce de 12 bytes: `nonceBase[0..4)` + contador `index` como uint64 BE.
  Uint8List nonceFor(int index) {
    final nonce = Uint8List(nonceBaseLength);
    nonce.setRange(0, 4, nonceBase.sublist(0, 4));
    final data = ByteData.sublistView(nonce);
    data.setUint32(4, (index >> 32) & 0xffffffff, Endian.big);
    data.setUint32(8, index & 0xffffffff, Endian.big);
    return nonce;
  }

  /// AAD de un frame: cabecera completa (47 bytes) + `index` uint32 BE.
  static Uint8List aadFor(List<int> headerBytes, int index) {
    final aad = Uint8List(headerBytes.length + 4);
    aad.setRange(0, headerBytes.length, headerBytes);
    ByteData.sublistView(aad)
        .setUint32(headerBytes.length, index & 0xffffffff, Endian.big);
    return aad;
  }

  /// Lee una cabecera. Devuelve `sharing_bundle_corrupt` si está truncada o si
  /// el magic no es `DDSE`, y `sharing_schema_unsupported` para una
  /// versión/flags/kdf desconocidos o una cota de iteraciones inválida
  /// (`0` o `> maxIterations` en un envelope cifrado). El servicio traduce el
  /// código a `AppError`.
  static BundleEnvelopeParse parse(List<int> bytes) {
    if (bytes.length < headerLength) {
      return const BundleEnvelopeInvalid(_codeCorrupt);
    }
    final view = ByteData.sublistView(
      Uint8List.fromList(bytes.sublist(0, headerLength)),
    );
    for (var i = 0; i < magic.length; i++) {
      if (view.getUint8(i) != magic[i]) {
        return const BundleEnvelopeInvalid(_codeCorrupt);
      }
    }
    if (view.getUint8(4) != version) {
      return const BundleEnvelopeInvalid(_codeUnsupported);
    }
    final flagsValue = view.getUint8(5);
    if (flagsValue & 0xfe != 0) {
      return const BundleEnvelopeInvalid(_codeUnsupported);
    }
    final encrypted = flagsValue & flagEncrypted != 0;
    final kdfValue = view.getUint8(6);
    final kdfSupported = encrypted
        ? kdfValue == kdfPbkdf2Sha256
        : kdfValue == kdfNone || kdfValue == kdfPbkdf2Sha256;
    if (!kdfSupported) {
      return const BundleEnvelopeInvalid(_codeUnsupported);
    }
    final iterations = view.getUint32(7, Endian.big);
    if (encrypted && (iterations == 0 || iterations > maxIterations)) {
      return const BundleEnvelopeInvalid(_codeUnsupported);
    }
    final high = view.getUint32(39, Endian.big);
    final low = view.getUint32(43, Endian.big);
    return BundleEnvelopeParsed(
      BundleEnvelopeHeader(
        flags: flagsValue,
        kdf: kdfValue,
        iterations: iterations,
        salt: bytes.sublist(11, 27),
        nonceBase: bytes.sublist(27, 39),
        cipherLength: (high << 32) | low,
      ),
    );
  }
}

/// Resultado tipado de [BundleEnvelopeHeader.parse].
sealed class BundleEnvelopeParse {
  const BundleEnvelopeParse();
}

const String _codeUnsupported = 'sharing_schema_unsupported';
const String _codeCorrupt = 'sharing_bundle_corrupt';

final class BundleEnvelopeParsed extends BundleEnvelopeParse {
  const BundleEnvelopeParsed(this.header);

  final BundleEnvelopeHeader header;
}

final class BundleEnvelopeInvalid extends BundleEnvelopeParse {
  const BundleEnvelopeInvalid(this.code);

  /// Código estable; el servicio lo convierte en `InvalidOperation` o
  /// `CouldNotExecute` según corresponda.
  final String code;
}
