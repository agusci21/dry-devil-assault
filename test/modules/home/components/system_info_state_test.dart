import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/home/components/system_info_panel/cubit/system_info_state.dart';

import '../../../test_helpers.dart';

void main() {
  final info = buildSystemInfo();
  const error = NotFound('x');

  test('SystemInfoInitial exposes empty props and value equality', () {
    const a = SystemInfoInitial();
    const b = SystemInfoInitial();
    expect(a.props, isEmpty);
    expect(a, equals(b));
    expect(a.hashCode, b.hashCode);
  });

  test('SystemInfoLoading exposes empty props and value equality', () {
    const a = SystemInfoLoading();
    expect(a.props, isEmpty);
    expect(a, equals(const SystemInfoLoading()));
  });

  test('SystemInfoLoaded exposes the info in props and value equality', () {
    final a = SystemInfoLoaded(info);
    final b = SystemInfoLoaded(info);
    expect(a.props, [info]);
    expect(a, equals(b));
    expect(a.hashCode, b.hashCode);
  });

  test('SystemInfoFailed exposes the error in props and value equality', () {
    const a = SystemInfoFailed(error);
    expect(a.props, [error]);
    expect(a, equals(const SystemInfoFailed(error)));
  });
}
