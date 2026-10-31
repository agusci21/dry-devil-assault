import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/bettercap/entities/bettercap_constants.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_event.dart';

void main() {
  group('BettercapEvent.parse', () {
    test('parsea un evento válido desde una cadena JSON', () {
      final raw = jsonEncode({
        'tag': 'endpoint.new',
        'time': '2026-10-30T12:01:02.330Z',
        'data': {'mac': 'b8:27:eb:12:34:56', 'ipv4': '192.168.1.23'},
      });

      final event = BettercapEvent.parse(raw, 7);

      expect(event.seq, 7);
      expect(event.tag, 'endpoint.new');
      expect(event.time, DateTime.utc(2026, 10, 30, 12, 1, 2, 330));
      expect(event.rawJson, raw);
      expect(event.truncated, isFalse);
      expect(event.malformed, isFalse);
      expect(event.displayTag, 'endpoint.new');
      expect(event.preview, raw);
      expect(event.detailRaw, raw);
      expect(
        event.timeLabel,
        BettercapEvent.formatTime(DateTime.utc(2026, 10, 30, 12, 1, 2, 330)),
      );
      expect(event.renderLine, '${event.timeLabel} endpoint.new $raw');
    });

    test('acepta un mapa ya decodificado y una hora DateTime', () {
      final time = DateTime(2026, 10, 30, 12, 1, 2, 330);
      final event = BettercapEvent.parse({
        'tag': 'sys.log',
        'time': time,
        'data': 'hola',
      }, 1);

      expect(event.tag, 'sys.log');
      expect(event.time, time);
      expect(event.malformed, isFalse);
      expect(event.rawJson, contains('sys.log'));
    });

    test('convierte tags no string y recorta espacios', () {
      final event = BettercapEvent.parse({
        'tag': '  endpoint.lost  ',
        'time': '2026-10-30T12:01:02Z',
      }, 2);
      final numeric = BettercapEvent.parse({
        'tag': 42,
        'time': '2026-10-30T12:01:02Z',
      }, 3);

      expect(event.tag, 'endpoint.lost');
      expect(numeric.tag, '42');
      expect(numeric.malformed, isFalse);
    });

    test('marca malformado un valor que no es JSON', () {
      final event = BettercapEvent.parse('no-es-json', 9);

      expect(event.seq, 9);
      expect(event.tag, isEmpty);
      expect(event.displayTag, 'desconocido');
      expect(event.time, isNull);
      expect(event.timeLabel, BettercapEvent.fallbackTimeLabel);
      expect(event.rawJson, 'no-es-json');
      expect(event.malformed, isTrue);
      expect(event.renderLine, startsWith('--:--:--.--- desconocido '));
    });

    test('marca malformado un JSON que no es objeto', () {
      final event = BettercapEvent.parse('[1,2]', 4);

      expect(event.malformed, isTrue);
      expect(event.tag, isEmpty);
      expect(event.time, isNull);
    });

    test('marca malformado si faltan tag o time', () {
      final noTag = BettercapEvent.parse('{"time":"2026-10-30T12:01:02Z"}', 1);
      final noTime = BettercapEvent.parse('{"tag":"sys.log"}', 2);
      final nullTag = BettercapEvent.parse(
        '{"tag":null,"time":"2026-10-30T12:01:02Z"}',
        3,
      );

      expect(noTag.malformed, isTrue);
      expect(noTag.tag, isEmpty);
      expect(noTime.malformed, isTrue);
      expect(noTime.tag, 'sys.log');
      expect(noTime.time, isNull);
      expect(nullTag.malformed, isTrue);
    });

    test('marca malformado si time no es ISO-8601', () {
      final invalid = BettercapEvent.parse(
        '{"tag":"sys.log","time":"ayer"}',
        1,
      );
      final empty = BettercapEvent.parse('{"tag":"sys.log","time":"   "}', 2);
      final notString = BettercapEvent.parse({
        'tag': 'sys.log',
        'time': 123,
      }, 3);

      expect(invalid.malformed, isTrue);
      expect(invalid.time, isNull);
      expect(empty.malformed, isTrue);
      expect(empty.time, isNull);
      expect(notString.malformed, isTrue);
      expect(notString.time, isNull);
    });

    test('tolera null y objetos sin serialización JSON', () {
      final nullEvent = BettercapEvent.parse(null, 1);
      final objectEvent = BettercapEvent.parse(Object(), 2);

      expect(nullEvent.rawJson, 'null');
      expect(nullEvent.malformed, isTrue);
      expect(objectEvent.rawJson, "Instance of 'Object'");
      expect(objectEvent.malformed, isTrue);
    });

    test('trunca el crudo al tope de detalle y la vista a 2048', () {
      final event = BettercapEvent.parse({
        'tag': 'sys.log',
        'time': '2026-10-30T12:01:02Z',
        'data': 'x' * 5000,
      }, 1);

      expect(event.truncated, isTrue);
      expect(event.malformed, isFalse);
      expect(event.rawJson.length, BettercapConstants.eventDetailMax);
      expect(
        event.rawJson.endsWith(BettercapConstants.truncatedSuffix),
        isTrue,
      );
      expect(event.preview.length, BettercapConstants.eventRawMax);
      expect(
        event.preview.endsWith(BettercapConstants.truncatedSuffix),
        isTrue,
      );
      expect(event.detailRaw.length, BettercapConstants.eventDetailMax);
      expect(
        event.detailRaw.endsWith(BettercapConstants.truncatedSuffix),
        isTrue,
      );
    });

    test('recorta solo la vista cuando el crudo cabe en el detalle', () {
      final event = BettercapEvent.parse({
        'tag': 'sys.log',
        'time': '2026-10-30T12:01:02Z',
        'data': 'y' * 3000,
      }, 1);

      expect(event.truncated, isFalse);
      expect(event.rawJson.length, greaterThan(2048));
      expect(event.rawJson.length, lessThan(4096));
      expect(event.preview.length, 2048);
      expect(
        event.preview.endsWith(BettercapConstants.truncatedSuffix),
        isTrue,
      );
      expect(event.detailRaw, event.rawJson);
    });
  });

  group('BettercapEvent render', () {
    test('formatea la hora local con milisegundos', () {
      final local = DateTime(2026, 10, 30, 9, 8, 7, 6);

      expect(BettercapEvent.formatTime(local), '09:08:07.006');
      expect(BettercapEvent.formatTime(null), BettercapEvent.fallbackTimeLabel);
    });

    test('escapa ESC en preview y detalle', () {
      const event = BettercapEvent(
        seq: 1,
        tag: 'sys.log',
        time: null,
        rawJson: '\x1b[31mrojo\x1b[0m',
      );

      expect(event.preview, r'\u001b[31mrojo\u001b[0m');
      expect(event.detailRaw, r'\u001b[31mrojo\u001b[0m');
      expect(BettercapEvent.escapeAnsi('\x1b[2J'), r'\u001b[2J');
      expect(BettercapEvent.escapeAnsi('sin-ansi'), 'sin-ansi');
    });

    test('acota un detalle construido directamente por encima de 4096', () {
      final event = BettercapEvent(
        seq: 1,
        tag: 'sys.log',
        time: null,
        rawJson: 'z' * 5000,
      );

      expect(event.detailRaw.length, 4096);
      expect(
        event.detailRaw.endsWith(BettercapConstants.truncatedSuffix),
        isTrue,
      );
      expect(event.preview.length, 2048);
    });
  });

  group('BettercapEvent igualdad', () {
    test('compara todos los campos', () {
      final time = DateTime.utc(2026, 10, 30);
      final event = BettercapEvent(
        seq: 1,
        tag: 'sys.log',
        time: time,
        rawJson: '{}',
        truncated: true,
        malformed: true,
      );
      final same = BettercapEvent(
        seq: 1,
        tag: 'sys.log',
        time: time,
        rawJson: '{}',
        truncated: true,
        malformed: true,
      );

      expect(event, same);
      expect(event.hashCode, same.hashCode);
      expect(event.props, [1, 'sys.log', time, '{}', true, true]);
      expect(event, isNot(same.copyWith(seq: 2)));
      expect(event, isNot(same.copyWith(tag: 'otro')));
      expect(event, isNot(same.copyWith(time: null)));
      expect(event, isNot(same.copyWith(rawJson: '[]')));
      expect(event, isNot(same.copyWith(truncated: false)));
      expect(event, isNot(same.copyWith(malformed: false)));
    });
  });
}
