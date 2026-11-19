/// Removes credentials from command arguments before they are written to disk.
///
/// Audit logs must be useful without becoming a secret leak. The app currently
/// runs tools such as nmap, hcxdumptool and apt-get; future tools (hashcat
/// wordlists/keys) may receive secrets on the command line, so redaction is
/// applied centrally to every command logged by `LoggingProcessRunner`.
abstract final class LogRedactor {
  static const String _mask = '***';

  static final RegExp _secretFlag = RegExp(
    r'^(?:--?)?(?:password|passwd|pass|psk|token|secret|api[-_]?key|key|wifi-sec\.psk)$',
    caseSensitive: false,
  );

  static final RegExp _inlineSecret = RegExp(
    r'(^|\s)(--?(?:password|passwd|pass|psk|token|secret|api[-_]?key|key)=)([^\s]+)',
    caseSensitive: false,
  );

  static final RegExp _keyValueSecret = RegExp(
    r'\b(password|passwd|pass|psk|token|secret|api[-_]?key|key)=([^\s,;]+)',
    caseSensitive: false,
  );

  static final RegExp _urlUserInfo = RegExp(
    r'([a-z][a-z0-9+.-]*://)([^/\s]+)@',
  );

  /// Returns a copy of [arguments] with secret values replaced by `***`.
  static List<String> redactArguments(List<String> arguments) {
    final redacted = <String>[];
    var redactNext = false;
    for (final argument in arguments) {
      if (redactNext) {
        redacted.add(_mask);
        redactNext = false;
        continue;
      }
      if (_secretFlag.hasMatch(argument)) {
        redacted.add(argument);
        redactNext = true;
        continue;
      }
      redacted.add(redactValue(argument));
    }
    return redacted;
  }

  /// Redacts inline secrets and URL userinfo from a single value.
  static String redactValue(String value) {
    return value
        .replaceAllMapped(
          _inlineSecret,
          (match) => '${match.group(1)}${match.group(2)}$_mask',
        )
        .replaceAllMapped(
          _keyValueSecret,
          (match) => '${match.group(1)}=$_mask',
        )
        .replaceAllMapped(_urlUserInfo, (match) => '${match.group(1)}$_mask@');
  }
}
