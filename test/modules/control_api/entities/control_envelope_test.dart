import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/control_api/entities/control_envelope.dart';

void main() {
  const envelope = ControlEnvelope(
    id: '1',
    type: 'hello',
    payload: {'client': 'dry-devil-bt/1.0'},
  );

  test('toJson flattens the payload next to v, id and type', () {
    expect(envelope.toJson(), {
      'v': 1,
      'id': '1',
      'type': 'hello',
      'client': 'dry-devil-bt/1.0',
    });
  });

  test('fromJson extracts the payload and defaults the version', () {
    final parsed = ControlEnvelope.fromJson({
      'id': '2',
      'type': 'catalog',
      'modules': ['nmap', 'system'],
    });

    expect(parsed.version, 1);
    expect(parsed.id, '2');
    expect(parsed.type, 'catalog');
    expect(parsed.payload, {
      'modules': ['nmap', 'system'],
    });
  });

  test('round-trips through a flat map', () {
    expect(ControlEnvelope.fromJson(envelope.toJson()), envelope);
  });

  test('fromJson reads an integer version', () {
    final parsed = ControlEnvelope.fromJson({
      'v': 1,
      'id': '3',
      'type': 'ping',
    });

    expect(parsed.version, 1);
    expect(parsed.payload, isEmpty);
  });

  test('fromJson falls back to version 1 for a non-integer v', () {
    final parsed = ControlEnvelope.fromJson({
      'v': '2',
      'id': '3',
      'type': 'ping',
    });

    expect(parsed.version, 1);
  });

  test('fromJson throws when id or type is missing or not a string', () {
    expect(
      () => ControlEnvelope.fromJson({'type': 'ping'}),
      throwsFormatException,
    );
    expect(() => ControlEnvelope.fromJson({'id': '1'}), throwsFormatException);
    expect(
      () => ControlEnvelope.fromJson({'id': 1, 'type': 'ping'}),
      throwsFormatException,
    );
  });

  test('equality includes version, id, type and payload', () {
    final copy = ControlEnvelope.fromJson(envelope.toJson());

    expect(copy, envelope);
    expect(copy.hashCode, envelope.hashCode);
    expect(copy.props, envelope.props);
    expect(const ControlEnvelope(id: '1', type: 'hello'), isNot(envelope));
  });
}
