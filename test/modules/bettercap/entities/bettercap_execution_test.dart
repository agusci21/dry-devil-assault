import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/bettercap/entities/bettercap_execution.dart';

import 'bettercap_fixtures.dart';

void main() {
  group('BettercapModuleState', () {
    test('copyWith reemplaza solo lo indicado y compara por valor', () {
      const module = BettercapModuleState(name: 'arp.spoof', running: true);

      expect(module.copyWith(), module);
      expect(module.props, ['arp.spoof', true]);

      final renamed = module.copyWith(name: 'net.sniff');
      expect(renamed.name, 'net.sniff');
      expect(renamed.running, isTrue);

      final stopped = module.copyWith(running: false);
      expect(stopped.name, 'arp.spoof');
      expect(stopped.running, isFalse);
      expect(stopped.props, ['arp.spoof', false]);
      expect(
        stopped,
        const BettercapModuleState(name: 'arp.spoof', running: false),
      );
      expect(stopped, isNot(module));
      expect(
        module.hashCode,
        const BettercapModuleState(name: 'arp.spoof', running: true).hashCode,
      );
    });
  });

  group('BettercapExecution', () {
    test('expone los módulos encendidos y si sigue corriendo', () {
      final execution = BettercapExecution(
        plan: testPlan(),
        startedAt: DateTime(2026, 10, 30, 12),
        modules: const [
          BettercapModuleState(name: 'arp.spoof', running: true),
          BettercapModuleState(name: 'net.sniff', running: false),
          BettercapModuleState(name: 'dns.spoof', running: true),
        ],
      );

      expect(execution.runningModules, ['arp.spoof', 'dns.spoof']);
      expect(execution.isRunning, isTrue);
      expect(execution.props, [
        execution.plan,
        DateTime(2026, 10, 30, 12),
        'arp.spoof:true,net.sniff:false,dns.spoof:true',
      ]);
    });

    test('sin módulos encendidos no está corriendo', () {
      final execution = BettercapExecution(
        plan: testPlan(),
        startedAt: DateTime(2026, 10, 30, 12),
        modules: const [
          BettercapModuleState(name: 'arp.spoof', running: false),
        ],
      );

      expect(execution.runningModules, isEmpty);
      expect(execution.isRunning, isFalse);
    });

    test('copyWith reemplaza plan, inicio y módulos', () {
      final execution = BettercapExecution(
        plan: testPlan(),
        startedAt: DateTime(2026, 10, 30, 12),
      );
      expect(execution.copyWith(), execution);
      expect(execution.modules, isEmpty);

      final otherPlan = testPlan(id: 'otro-plan');
      final changed = execution.copyWith(
        plan: otherPlan,
        startedAt: DateTime(2026, 10, 31),
        modules: const [BettercapModuleState(name: 'net.sniff', running: true)],
      );

      expect(changed.plan, otherPlan);
      expect(changed.startedAt, DateTime(2026, 10, 31));
      expect(changed.modules.single.name, 'net.sniff');
      expect(changed, isNot(execution));
    });

    test('compara por valor incluyendo el estado de los módulos', () {
      final execution = BettercapExecution(
        plan: testPlan(),
        startedAt: DateTime(2026, 10, 30, 12),
        modules: const [BettercapModuleState(name: 'arp.spoof', running: true)],
      );
      final same = BettercapExecution(
        plan: testPlan(),
        startedAt: DateTime(2026, 10, 30, 12),
        modules: const [BettercapModuleState(name: 'arp.spoof', running: true)],
      );
      final stopped = execution.copyWith(
        modules: const [
          BettercapModuleState(name: 'arp.spoof', running: false),
        ],
      );

      expect(execution, same);
      expect(execution.hashCode, same.hashCode);
      expect(execution, isNot(stopped));
    });
  });
}
