import 'dart:math';

import 'package:dry_devil/integrations/security/i_hotspot_credentials_generator.dart';

/// [IHotspotCredentialsGenerator] backed by [Random.secure].
///
/// The generated alphabet deliberately excludes characters that are awkward
/// inside QR payloads or `hostapd.conf`: `;`, `,`, `:`, `"`, `\` and spaces.
final class HotspotCredentialsGenerator
    implements IHotspotCredentialsGenerator {
  HotspotCredentialsGenerator({Random? random})
    : _random = random ?? Random.secure();

  static const String ssidPrefix = 'DryDevil-';
  static const int ssidSuffixLength = 6;
  static const int passwordLength = 32;

  static const String uppercase = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';
  static const String lowercase = 'abcdefghijklmnopqrstuvwxyz';
  static const String digits = '0123456789';
  static const String symbols = '!@#%*+?-_';
  static const String alphanumeric = uppercase + lowercase + digits;
  static const String all = alphanumeric + symbols;

  final Random _random;

  @override
  String generateSsid() {
    return '$ssidPrefix${_randomString(ssidSuffixLength, alphanumeric)}';
  }

  @override
  String generatePassword() {
    final characters = <String>[
      _pick(uppercase),
      _pick(lowercase),
      _pick(digits),
      _pick(symbols),
    ];
    while (characters.length < passwordLength) {
      characters.add(_pick(all));
    }
    _shuffle(characters);
    return characters.join();
  }

  String _randomString(int length, String alphabet) {
    return String.fromCharCodes(
      List<int>.generate(
        length,
        (_) => _pick(alphabet).codeUnitAt(0),
        growable: false,
      ),
    );
  }

  String _pick(String alphabet) => alphabet[_random.nextInt(alphabet.length)];

  /// Fisher-Yates shuffle, so the guaranteed classes are not always first.
  void _shuffle(List<String> items) {
    for (var index = items.length - 1; index > 0; index--) {
      final swapWith = _random.nextInt(index + 1);
      final value = items[index];
      items[index] = items[swapWith];
      items[swapWith] = value;
    }
  }
}
