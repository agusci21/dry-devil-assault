import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/control_api/codec/ndjson_codec.dart';
import 'package:dry_devil/modules/control_api/entities/control_envelope.dart';

void main() {
  const codec = NdjsonCodec();

  String? errorCode(Result<Object?> result) => result.errorOrNull?.code;

  test('encode appends the NDJSON newline', () {
    const envelope = ControlEnvelope(
      id: '1',
      type: 'hello',
      payload: {'client': 'dry-devil-bt/1.0'},
    );

    final encoded = codec.encode(envelope);

    expect(encoded, endsWith('\n'));
    expect('\n'.allMatches(encoded), hasLength(1));
    expect(
      encoded,
      '{"v":1,"id":"1","type":"hello","client":"dry-devil-bt/1.0"}\n',
    );
  });

  test('encode/decodeLine round-trips an envelope', () {
    const envelope = ControlEnvelope(
      id: '3',
      type: 'execute',
      payload: {
        'module': 'nmap',
        'action': 'scan',
        'arguments': {'target': '192.168.54.0/24'},
      },
    );

    final decoded = codec.decodeLine(codec.encode(envelope));

    expect(decoded.isSuccess, isTrue);
    expect(decoded.valueOrNull, envelope);
  });

  test('decodeLine accepts trailing CR and surrounding whitespace', () {
    final result = codec.decodeLine('  {"v":1,"id":"5","type":"ping"}\r\n');

    expect(result.isSuccess, isTrue);
    expect(result.valueOrNull?.type, 'ping');
  });

  test('decodeLine rejects empty and whitespace-only lines', () {
    expect(errorCode(codec.decodeLine('')), 'empty_line');
    expect(errorCode(codec.decodeLine('  \r\n\t ')), 'empty_line');
  });

  test('decodeLine rejects broken JSON', () {
    expect(errorCode(codec.decodeLine('{"id":')), 'invalid_json');
    expect(errorCode(codec.decodeLine('not json')), 'invalid_json');
  });

  test('decodeLine rejects payloads that are not JSON objects', () {
    expect(errorCode(codec.decodeLine('[]')), 'invalid_message');
    expect(errorCode(codec.decodeLine('42')), 'invalid_message');
  });

  test('decodeLine rejects a missing or non-string id', () {
    expect(errorCode(codec.decodeLine('{"type":"ping"}')), 'invalid_message');
    expect(
      errorCode(codec.decodeLine('{"id":7,"type":"ping"}')),
      'invalid_message',
    );
  });

  test('decodeLine rejects a missing or non-string type', () {
    expect(errorCode(codec.decodeLine('{"id":"1"}')), 'invalid_message');
    expect(
      errorCode(codec.decodeLine('{"id":"1","type":true}')),
      'invalid_message',
    );
  });

  test('decodeLine rejects unsupported protocol versions', () {
    expect(
      errorCode(codec.decodeLine('{"v":2,"id":"1","type":"ping"}')),
      'unsupported_protocol',
    );
    expect(
      errorCode(codec.decodeLine('{"v":"2","id":"1","type":"ping"}')),
      'unsupported_protocol',
    );
  });

  test('decodeLine treats a null v as version 1', () {
    final result = codec.decodeLine('{"v":null,"id":"1","type":"ping"}');

    expect(result.isSuccess, isTrue);
    expect(result.valueOrNull?.version, 1);
  });

  test('decodeLine never throws on arbitrary input', () {
    const inputs = [
      '',
      ' ',
      '\u0000',
      '{',
      'null',
      'true',
      '{"id":"1","type":"ping"}',
      '{"v":99,"id":"1","type":"ping"}',
      '{"v":1,"id":"1","type":"ping"}',
    ];

    for (final input in inputs) {
      expect(() => codec.decodeLine(input), returnsNormally);
    }
  });

  test('decodeObject returns a plain JSON object', () {
    final result = codec.decodeObject('{"v":1,"id":"1","type":"ping"}');

    expect(result.isSuccess, isTrue);
    expect(result.valueOrNull, {'v': 1, 'id': '1', 'type': 'ping'});
  });

  test('decodeObject reports empty_line, invalid_json and invalid_message', () {
    expect(errorCode(codec.decodeObject('')), 'empty_line');
    expect(errorCode(codec.decodeObject('{')), 'invalid_json');
    expect(errorCode(codec.decodeObject('[]')), 'invalid_message');
    expect(errorCode(codec.decodeObject('null')), 'invalid_message');
  });

  test('decodeObject never throws on arbitrary input', () {
    for (final input in ['', '{', '[]', 'not json', '\u0000']) {
      expect(() => codec.decodeObject(input), returnsNormally);
    }
  });
}
