import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/query/run_commands_query.dart';

void main() {
  test('RunBettercapCommandsQuery conserva los comandos sin sanear', () {
    final commands = <String>['net.recon on', 'x'];
    final query = RunBettercapCommandsQuery(commands);

    expect(query.commands, commands);
  });
}
