import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/nmap/entities/nmap_scan_config.dart';

/// Visual/semantic kind of a command token.
enum NmapTokenKind { executable, sudo, option, target, script, value }

/// One tappable word of the previewed command.
final class NmapCommandToken extends Equatable {
  const NmapCommandToken({required this.text, required this.kind, this.step});

  final String text;
  final NmapTokenKind kind;

  /// Step edited when the token is tapped. `null` means non-editable.
  final NmapStep? step;

  @override
  List<Object?> get props => [text, kind, step];
}

/// Human explanation of a command fragment.
final class NmapCommandSegment extends Equatable {
  const NmapCommandSegment({
    required this.title,
    required this.description,
    this.step,
  });

  final String title;
  final String description;
  final NmapStep? step;

  @override
  List<Object?> get props => [title, description, step];
}

/// Fully-built Nmap invocation plus its UI metadata.
final class NmapCommand extends Equatable {
  const NmapCommand({
    required this.executable,
    required this.arguments,
    required this.tokens,
    required this.segments,
    required this.summary,
    required this.isSudo,
    required this.targets,
  });

  final String executable;
  final List<String> arguments;
  final List<NmapCommandToken> tokens;
  final List<NmapCommandSegment> segments;
  final String summary;
  final bool isSudo;
  final List<String> targets;

  /// Command suitable for display/logging (arguments are not shell-escaped).
  String get display => tokens.map((token) => token.text).join(' ');

  @override
  List<Object?> get props => [
    executable,
    arguments.join('|'),
    tokens
        .map((token) => '${token.text}:${token.kind}:${token.step}')
        .join('|'),
    segments
        .map(
          (segment) =>
              '${segment.title}:${segment.description}:${segment.step}',
        )
        .join('|'),
    summary,
    isSudo,
    targets.join('|'),
  ];
}
