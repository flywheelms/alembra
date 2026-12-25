// The modal that explains a Local Model Gateway out of step with the client:
// shown once when the workbench opens, again from the Doctor, and worded for
// where the Local Model Gateway came from.

import 'package:alembra/app.dart';
import 'package:alembra/data/mock/mock_on_device.dart';
import 'package:alembra/data/repositories.dart';
import 'package:alembra/domain/models.dart';
import 'package:alembra/state/app_state.dart';
import 'package:alembra/ui/views/local_device_doctor.dart';
import 'package:alembra/version.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'local_model_gateway_launch_test.dart' show FakeLauncher, OlderGateway, withDevice;
import 'workbench_test.dart' show appStateOf;

final _dialog = find.byKey(const Key('local-model-gateway-mismatch'));

Future<void> _pump(WidgetTester tester, Services services) async {
  tester.view.physicalSize = const Size(1600, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(AlembraApp(services: services));
  await tester.pumpAndSettle();
}

String _dialogText(WidgetTester tester) => tester
    .widgetList<Text>(find.descendant(of: _dialog, matching: find.byType(Text)))
    .map((t) => t.data ?? '')
    .followedBy(
      tester
          .widgetList<SelectableText>(find.descendant(of: _dialog, matching: find.byType(SelectableText)))
          .map((t) => t.data ?? ''),
    )
    .join('\n');

void main() {
  testWidgets('the bundle of a build from source: package the Local Model Gateway and build again, once', (
    tester,
  ) async {
    final mock = OlderGateway(version: '0.1.0-176-g4eafca4', api: 0)
      ..localModelGatewayState = LocalModelGatewayState.stopped;
    await _pump(tester, withDevice(mock, FakeLauncher(mock, url: 'http://127.0.0.1:4001'), appVersion: null));

    expect(_dialog, findsOneWidget);
    expect(find.text('Local Model Gateway out of date'), findsOneWidget);
    final text = _dialogText(tester);
    expect(text, contains('version 0.1.0-176-g4eafca4'));
    expect(text, contains('built from source'));
    expect(text, contains('cd gateway && .venv/bin/python packaging/build.py && cd ..'));
    expect(text, contains('cd app && flutter build linux --debug && ./build/linux/x64/debug/bundle/alembra'));
    expect(text, contains('bin/alembra.sh'));

    await tester.tap(find.byKey(const Key('local-model-gateway-mismatch-close')));
    await tester.pumpAndSettle();
    expect(_dialog, findsNothing);

    // Checking again finds the same mismatch: it is not shown again by itself.
    final state = appStateOf(tester);
    await state.runDoctor();
    await tester.pumpAndSettle();
    expect(_dialog, findsNothing);

    // The Doctor offers it again.
    state.openDoctor();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('check-${DoctorCheckIds.localModelGateway}')), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('fix-update-local-model-gateway')));
    await tester.tap(find.byKey(const Key('fix-update-local-model-gateway')));
    await tester.pumpAndSettle();
    expect(_dialog, findsOneWidget);
  });

  testWidgets('one installed on its own: install it again', (tester) async {
    final mock = OlderGateway(version: '0.1.0', api: 0);
    await _pump(tester, withDevice(mock, FakeLauncher(mock)));

    expect(find.text('Local Model Gateway out of date'), findsOneWidget);
    final text = _dialogText(tester);
    expect(text, contains('installed on its own'));
    expect(text, contains('curl -fsSL https://alembra.org/local-model-gateway/install.sh | sh'));
    expect(text, contains('clear the Local Model Gateway URL'));
  });

  testWidgets('the bundle of a release: install Alembra again', (tester) async {
    final mock = OlderGateway(version: '0.1.0', api: 0)..localModelGatewayState = LocalModelGatewayState.stopped;
    await _pump(tester, withDevice(mock, FakeLauncher(mock, url: 'http://127.0.0.1:4001')));

    final text = _dialogText(tester);
    expect(text, contains('came with this copy of Alembra'));
    expect(find.text('Download Alembra'), findsOneWidget);
  });

  testWidgets('a newer Local Model Gateway: update Alembra', (tester) async {
    final mock = OlderGateway(version: '0.9.0', api: localModelGatewayApi + 1);
    await _pump(tester, withDevice(mock, FakeLauncher(mock)));

    expect(find.text('Alembra out of date'), findsOneWidget);
    expect(_dialogText(tester), contains('newer than this copy of Alembra'));
    expect(find.text('Download Alembra'), findsOneWidget);
  });

  testWidgets('no modal when the Local Model Gateway fits', (tester) async {
    final mock = MockOnDeviceService(stepInterval: const Duration(milliseconds: 1));
    await _pump(tester, withDevice(mock, FakeLauncher(mock)));
    expect(_dialog, findsNothing);
    expect(find.byType(LocalModelGatewayMismatchDialog), findsNothing);
  });
}
