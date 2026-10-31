import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/bettercap/entities/nmap_assist_suggestion.dart';

/// Resultado de ejecutar la ayuda Nmap.
sealed class RunNmapAssistOutput {
  const RunNmapAssistOutput();
}

final class RunNmapAssistSuccess extends RunNmapAssistOutput {
  const RunNmapAssistSuccess(this.suggestions);

  final List<NmapAssistSuggestion> suggestions;
}

final class RunNmapAssistFailed extends RunNmapAssistOutput {
  const RunNmapAssistFailed(this.error);

  final AppError error;
}
