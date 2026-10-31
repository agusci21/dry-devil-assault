import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/bettercap/entities/bettercap_engine_phase.dart';

void main() {
  group('BettercapEnginePhase', () {
    test('expone etiquetas en español', () {
      expect(BettercapEnginePhase.missing.label, 'Sin instalar');
      expect(BettercapEnginePhase.orphan.label, 'Huérfano');
      expect(BettercapEnginePhase.stopped.label, 'Detenido');
      expect(BettercapEnginePhase.starting.label, 'Iniciando');
      expect(BettercapEnginePhase.ready.label, 'Listo');
      expect(BettercapEnginePhase.running.label, 'Ejecutando');
      expect(BettercapEnginePhase.stopping.label, 'Deteniendo');
      expect(BettercapEnginePhase.failed.label, 'Error');
      expect(BettercapEnginePhase.degraded.label, 'Degradado');
    });

    test('mantiene el orden del contrato', () {
      expect(BettercapEnginePhase.values.map((phase) => phase.name), [
        'missing',
        'orphan',
        'stopped',
        'starting',
        'ready',
        'running',
        'stopping',
        'failed',
        'degraded',
      ]);
    });
  });

  group('BettercapPlanPhase', () {
    test('expone etiquetas en español', () {
      expect(BettercapPlanPhase.idle.label, 'Sin plan');
      expect(BettercapPlanPhase.configuring.label, 'Configurando');
      expect(BettercapPlanPhase.starting.label, 'Iniciando');
      expect(BettercapPlanPhase.running.label, 'En ejecución');
      expect(BettercapPlanPhase.stopping.label, 'Deteniendo');
      expect(BettercapPlanPhase.finished.label, 'Finalizado');
      expect(BettercapPlanPhase.failed.label, 'Error');
    });
  });

  group('BettercapView', () {
    test('expone etiquetas en español', () {
      expect(BettercapView.session.label, 'Sesión');
      expect(BettercapView.hosts.label, 'Hosts');
      expect(BettercapView.events.label, 'Eventos');
      expect(BettercapView.plan.label, 'Plan');
    });
  });

  group('BettercapStopReason', () {
    test('expone etiquetas en español', () {
      expect(BettercapStopReason.manual.label, 'Manual');
      expect(BettercapStopReason.timeout.label, 'Tiempo agotado');
      expect(BettercapStopReason.engineLost.label, 'Motor perdido');
      expect(BettercapStopReason.appExit.label, 'Cierre de la app');
      expect(BettercapStopReason.failed.label, 'Fallo');
    });

    test('mantiene el orden del contrato', () {
      expect(BettercapStopReason.values.map((reason) => reason.name), [
        'manual',
        'timeout',
        'engineLost',
        'appExit',
        'failed',
      ]);
    });
  });

  group('BettercapRunResult', () {
    test('expone etiquetas en español', () {
      expect(BettercapRunResult.stopped.label, 'Detenido');
      expect(BettercapRunResult.failed.label, 'Fallido');
    });
  });
}
