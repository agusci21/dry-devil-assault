import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_cubit.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_state.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/steps/device_step.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/widgets/option_card.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_device.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_launch_data.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/detect_devices/detect_devices_output.dart';

import '../../../../test_helpers.dart';
import '../../hashcat_test_helpers.dart';

const _cpu = HashcatDevice(
  backendName: 'OpenCL',
  deviceId: 1,
  type: HashcatDeviceType.cpu,
  name: 'Cortex-A53',
  vendor: 'Broadcom',
  memoryMb: 512,
);

const _gpu = HashcatDevice(
  backendName: 'OpenCL',
  deviceId: 2,
  type: HashcatDeviceType.gpu,
  name: 'GeForce GTX 1050',
  vendor: 'NVIDIA',
  memoryMb: 4096,
);

const _seed = HashcatLaunchData(
  targetLabel: 'Casa',
  hashPath: '/tmp/a.hc22000',
  hashCount: 2,
  networks: [],
  autoStopped: false,
);

FakeHashcatService _service({
  DetectHashcatDevicesOutput output = const HashcatDevicesSuccess([_cpu, _gpu]),
}) {
  return FakeHashcatService()..devicesOutput = output;
}

Widget _host(HashcatCubit cubit) {
  return wrap(
    SingleChildScrollView(
      child: BlocBuilder<HashcatCubit, HashcatState>(
        bloc: cubit,
        builder: (context, state) => DeviceStep(state: state, cubit: cubit),
      ),
    ),
  );
}

HashcatOptionCard _card(WidgetTester tester, int index) {
  return tester.widget<HashcatOptionCard>(
    find.byKey(ValueKey<String>('device-$index')),
  );
}

void main() {
  testWidgets('lists CPU and GPU devices with type, backend and flag', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    final cubit = buildHashcatCubit(service: _service(), seed: _seed);
    addTearDown(cubit.close);
    await cubit.load();

    await tester.pumpWidget(_host(cubit));
    await tester.pump();

    expect(find.text('Cortex-A53'), findsOneWidget);
    expect(find.text('GeForce GTX 1050'), findsOneWidget);
    expect(find.text('Tipo: CPU · Backend: OpenCL'), findsOneWidget);
    expect(find.text('Tipo: GPU · Backend: OpenCL'), findsOneWidget);
    expect(find.text('Backend -D 1'), findsOneWidget);
    expect(find.text('Backend -D 2'), findsOneWidget);
    expect(find.text('Memoria: 4096 MB'), findsOneWidget);
    expect(find.text('Seleccionado'), findsOneWidget);
    expect(find.text('2 dispositivos'), findsOneWidget);
    final gpuLine = tester.widget<DdText>(
      find.widgetWithText(DdText, 'GPU disponible'),
    );
    expect(gpuLine.color, AppColors.primary);
    expect(_card(tester, 0).selected, isTrue);
    expect(_card(tester, 1).selected, isFalse);
    expect(
      find.textContaining('En Raspberry Pi normalmente solo hay CPU'),
      findsOneWidget,
    );
  });

  testWidgets('selects a device by index', (tester) async {
    setViewport(tester, const Size(1024, 768));
    final cubit = buildHashcatCubit(service: _service(), seed: _seed);
    addTearDown(cubit.close);
    await cubit.load();

    await tester.pumpWidget(_host(cubit));
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey<String>('device-1')));
    await tester.pumpAndSettle();

    expect(cubit.state.selectedDeviceIndex, 1);
    expect(_card(tester, 1).selected, isTrue);
    expect(_card(tester, 0).selected, isFalse);
  });

  testWidgets('shows the detected hash mode and WPA family', (tester) async {
    setViewport(tester, const Size(1024, 768));
    final cubit = buildHashcatCubit(service: _service(), seed: _seed);
    addTearDown(cubit.close);
    await cubit.load();

    await tester.pumpWidget(_host(cubit));
    await tester.pump();

    expect(find.text('22000 · WPA/PMKID (familia 22000)'), findsOneWidget);
  });

  testWidgets('shows a loading indicator while detecting devices', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    final gate = Completer<void>();
    final service = _service()..gate = gate;
    final cubit = buildHashcatCubit(service: service, seed: _seed);
    addTearDown(cubit.close);

    unawaited(cubit.load());
    await tester.pumpWidget(_host(cubit));
    await tester.pump();

    expect(find.text('Detectando dispositivos…'), findsOneWidget);

    gate.complete();
    await tester.pumpAndSettle();
    expect(find.text('Detectando dispositivos…'), findsNothing);
  });

  testWidgets('shows the detection error and retries', (tester) async {
    setViewport(tester, const Size(1024, 768));
    final service = _service(
      output: const HashcatDevicesFailed(NotFound('no_devices')),
    );
    final cubit = buildHashcatCubit(service: service, seed: _seed);
    addTearDown(cubit.close);
    await cubit.load();

    await tester.pumpWidget(_host(cubit));
    await tester.pump();

    expect(find.text('no_devices'), findsOneWidget);
    expect(find.text('Reintentar'), findsOneWidget);

    service.devicesOutput = const HashcatDevicesSuccess([_cpu]);
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();

    expect(service.detectCalls, 2);
    expect(find.text('Cortex-A53'), findsOneWidget);
    expect(find.text('no_devices'), findsNothing);
  });

  testWidgets('explains the OpenCL problem and shows vendor commands', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    final service = _service(output: const HashcatDevicesSuccess([]));
    final cubit = buildHashcatCubit(service: service, seed: _seed);
    addTearDown(cubit.close);
    await cubit.load();

    await tester.pumpWidget(_host(cubit));
    await tester.pump();

    expect(
      find.textContaining('hashcat no ve dispositivos OpenCL'),
      findsOneWidget,
    );
    expect(find.text('Cómo habilitar la GPU/CPU'), findsOneWidget);
    expect(find.text('mesa-opencl-icd'), findsNothing);

    await tester.tap(find.text('Cómo habilitar la GPU/CPU'));
    await tester.pumpAndSettle();

    expect(find.textContaining('mesa-opencl-icd clinfo'), findsOneWidget);
    expect(find.textContaining('rocm-opencl-runtime'), findsOneWidget);
    expect(find.textContaining('intel-opencl-icd'), findsOneWidget);
    expect(find.textContaining('pocl-opencl-icd'), findsOneWidget);
    expect(find.textContaining('clinfo -l'), findsWidgets);
    expect(find.textContaining('Backend Device ID'), findsOneWidget);
  });

  testWidgets('retries detection through refreshDevices', (tester) async {
    setViewport(tester, const Size(1024, 768));
    final service = _service(output: const HashcatDevicesSuccess([]));
    final cubit = buildHashcatCubit(service: service, seed: _seed);
    addTearDown(cubit.close);
    await cubit.load();
    final phaseBefore = cubit.state.phase;
    final stepBefore = cubit.state.step;

    await tester.pumpWidget(_host(cubit));
    await tester.pump();

    service.devicesOutput = const HashcatDevicesSuccess([_cpu]);
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();

    expect(service.detectCalls, 2);
    expect(find.text('Cortex-A53'), findsOneWidget);
    expect(find.text('1 dispositivo'), findsOneWidget);
    expect(find.text('GPU disponible'), findsNothing);
    expect(cubit.state.phase, phaseBefore);
    expect(cubit.state.step, stepBefore);
  });

  testWidgets('offers an explicit retry button with devices present', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    final service = _service();
    final cubit = buildHashcatCubit(service: service, seed: _seed);
    addTearDown(cubit.close);
    await cubit.load();

    await tester.pumpWidget(_host(cubit));
    await tester.pump();

    await tester.tap(find.text('Reintentar detección'));
    await tester.pumpAndSettle();

    expect(service.detectCalls, 2);
  });
}
