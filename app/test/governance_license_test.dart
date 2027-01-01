import 'package:alembra/domain/models.dart';
import 'package:alembra/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'workbench_test.dart' show appStateOf, pumpApp;

void main() {
  group('license terms', () {
    test('permissive licenses need no reminder', () {
      for (final l in ['apache-2.0', 'MIT', 'bsd-3-clause']) {
        expect(licenseTerms(l), ModelLicenseTerms.permissive, reason: l);
        expect(licenseReminder(l), isNull, reason: l);
      }
    });

    test('Llama 2 and 3 forbid improving other models with their outputs', () {
      expect(licenseTerms('llama3'), ModelLicenseTerms.noTrainingOtherModels);
      expect(licenseTerms('llama2'), ModelLicenseTerms.noTrainingOtherModels);
      expect(licenseReminder('llama3'), contains('improve other large language models'));
    });

    test('Llama 3.1 and later ask for attribution', () {
      for (final l in ['llama3.1', 'llama3.3', 'llama4']) {
        expect(licenseTerms(l), ModelLicenseTerms.llamaAttribution, reason: l);
      }
      expect(licenseReminder('llama4'), contains('Built with Llama'));
    });

    test('Gemma makes trained models derivatives', () {
      expect(licenseTerms('gemma'), ModelLicenseTerms.gemmaDerivative);
      expect(licenseReminder('gemma'), contains('Gemma model derivative'));
    });

    test('anything else asks to check the model card', () {
      for (final l in ['other', 'cc-by-nc-4.0', null]) {
        expect(licenseTerms(l), ModelLicenseTerms.unknown, reason: '$l');
        expect(licenseReminder(l), contains('model card'), reason: '$l');
      }
    });
  });

  group('the BYOM Governance toggle', () {
    Future<AppState> open(WidgetTester tester, String id) async {
      await pumpApp(tester, size: const Size(1600, 2400));
      final state = appStateOf(tester);
      state.checkDeviceReadiness();
      await tester.pumpAndSettle();
      state.setView(AppView.roster);
      state.selectModel(id);
      await tester.pumpAndSettle();
      return state;
    }

    Finder inGovernance(Finder f) => find.descendant(of: find.byKey(const Key('license-governance')), matching: f);

    testWidgets('shows the license, with no reminder for a permissive one', (tester) async {
      await open(tester, 'qwen-coder');
      expect(inGovernance(find.text('Apache 2.0')), findsOneWidget);
      expect(find.byKey(const Key('license-reminder')), findsNothing);
    });

    testWidgets('warns while a restricted model is training-eligible', (tester) async {
      await open(tester, 'gemma-12b');
      expect(inGovernance(find.text('Gemma')), findsOneWidget);
      expect(find.byKey(const Key('license-reminder')), findsOneWidget);
      expect(find.byKey(const Key('license-warning')), findsOneWidget);
      expect(find.textContaining('Gemma model derivative'), findsOneWidget);
    });

    testWidgets('RAG-only turns the warning into information', (tester) async {
      final state = await open(tester, 'llama-8b');
      expect(find.byKey(const Key('license-warning')), findsOneWidget);
      expect(find.textContaining('Built with Llama'), findsOneWidget);
      await tester.tap(find.byKey(const Key('training-data-toggle')));
      await tester.pumpAndSettle();
      expect(state.modelById('llama-8b')!.governance, Governance.ragOnly);
      expect(find.byKey(const Key('license-warning')), findsNothing);
      expect(find.textContaining('RAG-only keeps its answers out of training.'), findsOneWidget);
    });

    testWidgets('other categories show no license', (tester) async {
      await open(tester, 'claude');
      expect(find.byKey(const Key('license-governance')), findsNothing);
    });
  });
}
