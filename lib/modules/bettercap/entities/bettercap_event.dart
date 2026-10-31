import 'dart:convert';

import 'package:equatable/equatable.dart';

import 'bettercap_constants.dart';

const Object _unset = Object();

/// Un evento crudo recibido del motor Bettercap.
///
/// [rawJson] conserva hasta [BettercapConstants.eventDetailMax] caracteres. La
/// vista cruda usa [preview] (2048 caracteres con sufijo de truncado) y el
/// detalle usa [detailRaw]. El texto se escapa para render con [escapeAnsi].
final class BettercapEvent extends Equatable {
  const BettercapEvent({
    required this.seq,
    required this.tag,
    required this.time,
    required this.rawJson,
    this.truncated = false,
    this.malformed = false,
  });

  /// Secuencia local monótona, usada como key de la lista.
  final int seq;

  /// Tag del evento; vacío cuando el JSON no se pudo interpretar.
  final String tag;

  /// Hora del evento; `null` cuando falta o es inválida.
  final DateTime? time;

  /// JSON original, acotado a [BettercapConstants.eventDetailMax] caracteres.
  final String rawJson;

  /// El JSON original superaba el tope de detalle y fue recortado.
  final bool truncated;

  /// El valor no era JSON válido o le faltaba `tag`/`time`.
  final bool malformed;

  /// Texto mostrado cuando el evento no trae una hora válida.
  static const String fallbackTimeLabel = '--:--:--.---';

  /// Parsea un evento de Bettercap de forma tolerante.
  ///
  /// [raw] puede ser la cadena JSON del WebSocket o un mapa ya decodificado.
  /// Nunca lanza: un valor inválido produce un evento [malformed] que conserva
  /// el crudo para la vista.
  factory BettercapEvent.parse(Object? raw, int seq) {
    final text = _sourceText(raw);
    final truncated = text.length > BettercapConstants.eventDetailMax;
    final rawJson = _clip(text, BettercapConstants.eventDetailMax);

    Object? decoded;
    var malformed = false;
    if (raw is String) {
      try {
        decoded = jsonDecode(raw);
      } on FormatException {
        malformed = true;
      }
    } else {
      decoded = raw;
    }

    var tag = '';
    DateTime? time;
    if (!malformed) {
      if (decoded is Map) {
        final parsedTag = decoded['tag']?.toString().trim() ?? '';
        if (parsedTag.isEmpty) {
          malformed = true;
        } else {
          tag = parsedTag;
        }
        time = _parseTime(decoded['time']);
        if (time == null) malformed = true;
      } else {
        malformed = true;
      }
    }

    return BettercapEvent(
      seq: seq,
      tag: tag,
      time: time,
      rawJson: rawJson,
      truncated: truncated,
      malformed: malformed,
    );
  }

  /// Hora en formato `HH:MM:SS.mmm` (hora local), o el marcador de fallback.
  static String formatTime(DateTime? value) {
    if (value == null) return fallbackTimeLabel;
    final local = value.toLocal();
    String two(int part) => part.toString().padLeft(2, '0');
    final millis = local.millisecond.toString().padLeft(3, '0');
    return '${two(local.hour)}:${two(local.minute)}:${two(local.second)}.'
        '$millis';
  }

  /// Etiqueta de tag para la UI; `desconocido` si el evento es malformado.
  String get displayTag => tag.isEmpty ? 'desconocido' : tag;

  /// Hora lista para render.
  String get timeLabel => formatTime(time);

  /// JSON recortado a 2048 caracteres, con sufijo si hace falta.
  String get preview {
    return escapeAnsi(_clip(rawJson, BettercapConstants.eventRawMax));
  }

  /// JSON completo (hasta 4096 caracteres) para el detalle.
  String get detailRaw {
    return escapeAnsi(_clip(rawJson, BettercapConstants.eventDetailMax));
  }

  /// Línea `HH:MM:SS.mmm TAG <json>` de la vista cruda.
  String get renderLine => '$timeLabel $displayTag $preview';

  /// Escapa el carácter ESC para que el render no interprete ANSI.
  static String escapeAnsi(String value) => value.replaceAll('\x1b', r'\u001b');

  BettercapEvent copyWith({
    int? seq,
    String? tag,
    Object? time = _unset,
    String? rawJson,
    bool? truncated,
    bool? malformed,
  }) {
    return BettercapEvent(
      seq: seq ?? this.seq,
      tag: tag ?? this.tag,
      time: identical(time, _unset) ? this.time : time as DateTime?,
      rawJson: rawJson ?? this.rawJson,
      truncated: truncated ?? this.truncated,
      malformed: malformed ?? this.malformed,
    );
  }

  @override
  List<Object?> get props => [seq, tag, time, rawJson, truncated, malformed];
}

String _sourceText(Object? raw) {
  if (raw is String) return raw;
  try {
    return jsonEncode(raw);
  } on JsonUnsupportedObjectError {
    return '$raw';
  }
}

String _clip(String value, int max) {
  if (value.length <= max) return value;
  final suffix = BettercapConstants.truncatedSuffix;
  return value.substring(0, max - suffix.length) + suffix;
}

DateTime? _parseTime(Object? raw) {
  if (raw is DateTime) return raw;
  if (raw is! String) return null;
  final value = raw.trim();
  return value.isEmpty ? null : DateTime.tryParse(value);
}
