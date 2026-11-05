import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/integrations/network/local_address_source.dart';

void main() {
  test('respects the priority order provided by the lister', () async {
    final source = LocalAddressSource(
      addressLister: () async => ['10.42.0.1', '192.168.1.5'],
    );

    expect(await source.primaryAddress(), '10.42.0.1');
  });

  test('keeps the WiFi address when the USB gadget is also up', () async {
    final source = LocalAddressSource(
      addressLister: () async => ['192.168.1.5', '10.42.0.1'],
    );

    expect(await source.primaryAddress(), '192.168.1.5');
  });

  test('returns the first routable address', () async {
    final source = LocalAddressSource(
      addressLister: () async => ['192.168.1.5', '10.0.0.2'],
    );

    expect(await source.primaryAddress(), '192.168.1.5');
  });

  test('skips link-local addresses', () async {
    final source = LocalAddressSource(
      addressLister: () async => ['169.254.10.1', '10.0.0.2'],
    );

    expect(await source.primaryAddress(), '10.0.0.2');
  });

  test('keeps a link-local address when it is the only one', () async {
    final source = LocalAddressSource(
      addressLister: () async => ['169.254.10.1'],
    );

    expect(await source.primaryAddress(), '169.254.10.1');
  });

  test('returns null without addresses', () async {
    final source = LocalAddressSource(addressLister: () async => []);

    expect(await source.primaryAddress(), isNull);
  });

  test('returns null when the lister throws', () async {
    final source = LocalAddressSource(
      addressLister: () async => throw StateError('no network'),
    );

    expect(await source.primaryAddress(), isNull);
  });

  test('reads the real interfaces without throwing', () async {
    final address = await LocalAddressSource().primaryAddress();

    expect(address == null || address.isNotEmpty, isTrue);
  });

  test('exposes the field host constant', () {
    expect(LocalAddressSource.fieldHost, '10.42.0.1');
  });
}
