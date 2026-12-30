// The Drive store in the app (Consultation C4): signed in, the app's
// consultations come from the user's Drive, what is done here is uploaded,
// and another device's changes show up in Consultations.

import 'dart:async';
import 'dart:math';

import 'package:alembra/data/drive/drive_client.dart';
import 'package:alembra/data/mock/mock_knowledge_cloud.dart';
import 'package:alembra/data/sync/drive_knowledge_cloud.dart';
import 'package:alembra/data/sync/local_store.dart';
import 'package:alembra/domain/models.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast_memory.dart';

import 'fake_drive.dart';
import 'google_drive_test.dart' show TokenAuth;
import 'sign_in_screen_test.dart' show FakeAuth, ada, appState, driveRootOn, pumpApp;
import 'test_helpers.dart';

DriveKnowledgeCloudService store(String device, int seed) => DriveKnowledgeCloudService(
  openStore: (account) => LocalStore.open(databaseFactoryMemory, '$device/$account'),
  deleteStore: (account) => databaseFactoryMemory.deleteDatabase('$device/$account'),
  deviceName: device,
  fallback: MockKnowledgeCloudService(),
  pollInterval: const Duration(days: 1),
  random: Random(seed),
);

void main() {
  testWidgets(
    'signed in, the app shows the Drive store, uploads its changes and hears other devices',
    (tester) async {
      final drive = FakeDrive();
      drive.add(name: 'Alembra', id: 'root', appProperties: {'alembraRoot': '1'});
      final auth = TokenAuth();
      final other = store('Other device', 2);
      final here = store('This device', 1);
      addTearDown(() async {
        await databaseFactoryMemory.deleteDatabase('Other device/account-${ada.id}');
        await databaseFactoryMemory.deleteDatabase('This device/account-${ada.id}');
      });

      // Another device already saved a consultation.
      await tester.runAsync(() async {
        await other.openFor(ada.id);
        other.connect(DriveClient(auth: auth, http: Dio()..httpClientAdapter = drive, sleep: (_) async {}), 'root');
        await other.createConsultation(Conversation(id: 'remote', title: '', turns: []));
        await other.renameConsultation('remote', 'From the other device');
        await other.sync();
      });

      // Opened here, outside the test's fake clock; the app finds it open.
      await tester.runAsync(() => here.openFor(ada.id));
      final signIn = FakeAuth(remembered: ada)..token = 'ya29.good';
      await pumpApp(tester, fastServices(auth: signIn, driveRoot: driveRootOn(drive, signIn), knowledgeCloud: here));
      // Syncs as the app does, then lets dio's answers through: they pass
      // through real time and the test's fake clock in turn.
      Future<void> settle() async {
        unawaited(here.sync());
        for (var i = 0; i < 100; i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 2)));
          await tester.pump(const Duration(milliseconds: 10));
          final s = here.syncStatus.value;
          if (i > 5 && !s.syncing && s.pending == 0) break;
        }
        await tester.pumpAndSettle();
      }

      await settle();
      final state = appState(tester);
      // The user's own data, not the sample consultations.
      expect(state.conversations.map((c) => c.title), ['From the other device']);
      expect(find.text('From the other device'), findsWidgets);
      expect(find.text('Drive: synced'), findsOneWidget);

      // A change here is uploaded.
      state.newConversation();
      state.describeConsultation('Made here');
      await settle();
      expect(state.pendingUploads, 0);
      await tester.runAsync(other.sync);
      final onOther = await tester.runAsync(() => other.listConsultations());
      expect(onOther!.items.map((h) => h.title), containsAll(['From the other device', 'Made here']));

      // Another device's change shows up.
      await tester.runAsync(() async {
        await other.renameConsultation('remote', 'Renamed elsewhere');
        await other.sync();
      });
      await settle();
      expect(find.text('Renamed elsewhere'), findsWidgets);

      // A turn another device is still answering arrives midway, then its
      // answer arrives: the answer shows, not a response stuck waiting.
      final turn = Turn(
        id: 't-remote',
        prompt: 'what is the capital of Spain',
        createdAt: DateTime(2026, 12, 29),
        responses: [ModelResponse(modelId: 'm1', blindLabel: 'A')],
      );
      await tester.runAsync(() async {
        await other.appendTurn('remote', turn);
        await other.sync();
      });
      await settle();
      Turn shown() => state.conversations.firstWhere((c) => c.id == 'remote').turns.single;
      expect(shown().responses.single.status, ResponseStatus.waiting);
      expect(state.responseInterrupted(shown().responses.single), isTrue);
      final answer = ModelResponse(modelId: 'm1', blindLabel: 'A')
        ..text = 'Madrid'
        ..status = ResponseStatus.done;
      await tester.runAsync(() async {
        await other.recordResponse('remote', 't-remote', answer);
        await other.sync();
      });
      await settle();
      expect(shown().responses.single.status, ResponseStatus.done);
      expect(shown().responses.single.text, 'Madrid');

      await tester.runAsync(() async {
        await here.close();
        await other.close();
      });
    },
    timeout: const Timeout(Duration(seconds: 60)),
  );

  for (final wipe in [false, true]) {
    testWidgets(
      wipe
          ? "with Erase this device's copy on, signing out erases the local copy"
          : 'by default, signing out keeps the local copy',
      (tester) async {
        final drive = FakeDrive();
        drive.add(name: 'Alembra', id: 'root', appProperties: {'alembraRoot': '1'});
        final here = store('This device', 1);
        final path = 'This device/account-${ada.id}';
        addTearDown(() => databaseFactoryMemory.deleteDatabase(path));
        await tester.runAsync(() async {
          await here.openFor(ada.id);
          await here.createConsultation(Conversation(id: 'c1', title: '', turns: []));
          await here.renameConsultation('c1', 'Confidential');
        });
        final signIn = FakeAuth(remembered: ada)..token = 'ya29.good';
        await pumpApp(tester, fastServices(auth: signIn, driveRoot: driveRootOn(drive, signIn), knowledgeCloud: here));
        final state = appState(tester);
        expect(state.config.wipeLocalCopyOnSignOut, isFalse);
        if (wipe) await tester.runAsync(() => state.setWipeLocalCopyOnSignOut(true));
        await tester.runAsync(state.signOut);
        await tester.pumpAndSettle();
        final left = await tester.runAsync(() async {
          final s = await LocalStore.open(databaseFactoryMemory, path);
          final records = await s.records();
          await s.close();
          return records;
        });
        expect(left, wipe ? isEmpty : isNotEmpty);
      },
      timeout: const Timeout(Duration(seconds: 60)),
    );
  }
}
