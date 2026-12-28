// Settings and the Model Inventory follow the user to every device through
// Firestore in their own Google Cloud project (D75): two simulated devices,
// each with its own local copy, over one FakeFirestore.

import 'package:alembra/data/firestore/config_sync.dart';
import 'package:alembra/data/firestore/firestore_client.dart';
import 'package:alembra/data/firestore_schema.dart';
import 'package:alembra/data/mock/mock_firestore.dart';
import 'package:alembra/data/mock/mock_repositories.dart';
import 'package:alembra/data/mock/review_store.dart';
import 'package:alembra/domain/models.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_firestore.dart';
import 'google_drive_test.dart' show TokenAuth;

const ada = 'ada-sub';

class Device {
  Device(this.firestore) {
    sync = ConfigSync(
      local: local,
      store: store,
      resetLocal: () => local.replaceAll(sampleFirestoreDocuments()),
      pollInterval: const Duration(hours: 1),
    );
  }

  final FakeFirestore firestore;
  final local = seededMockFirestore();
  final store = MemoryReviewStore();
  late final ConfigSync sync;
  late final config = MockConfigRepository(firestore: local);
  late final roster = MockRosterRepository(firestore: local);

  FirestoreClient get client => FirestoreClient(
    auth: TokenAuth(),
    projectId: 'alembra',
    http: Dio()..httpClientAdapter = firestore,
    sleep: (_) async {},
  );

  Future<void> start([String account = ada]) async {
    sync.connect(client, account);
    await sync.sync();
  }
}

void main() {
  late FakeFirestore firestore;
  late Device a, b;

  setUp(() {
    firestore = FakeFirestore();
    a = Device(firestore);
    b = Device(firestore);
  });

  tearDown(() {
    a.sync.disconnect();
    b.sync.disconnect();
  });

  group("Firestore's typed values", () {
    test('JSON-like data survives the round trip', () {
      final data = <String, Object?>{
        'n': null,
        'b': true,
        'i': 42,
        'd': 0.7,
        's': 'text',
        'l': [1, 'two', false],
        'm': {
          'nested': {'x': 1.5},
        },
      };
      expect(decodeFields(encodeFields(data)), data);
      expect(encodeValue(42), {'integerValue': '42'});
    });
  });

  test('the first device sends its settings and Model Inventory; a new device takes them', () async {
    await a.config.save(
      (await a.config.load())
        ..keybindings = {
          'showRefinement': ['ctrl+shift+r'],
        },
    );
    await a.start();
    expect(a.sync.status.value.state, FirestoreState.ready);
    expect(firestore.docs['users/$ada/settings/app']?['keybindings'], {
      'showRefinement': ['ctrl+shift+r'],
    });
    expect(firestore.docs.keys.where((k) => k.startsWith('users/$ada/roster/')), isNotEmpty);

    await b.start();
    expect((await b.config.load()).keybindings, {
      'showRefinement': ['ctrl+shift+r'],
    });
    expect((await b.roster.loadRoster()).map((m) => m.id), (await a.roster.loadRoster()).map((m) => m.id));
  });

  test('a change on one device reaches the other, and the other hears of it', () async {
    await a.start();
    await b.start();
    var heard = 0;
    b.sync.remoteChanges.listen((_) => heard++);
    await a.config.save((await a.config.load())..blindModeDefault = true);
    await a.sync.sync();
    await b.sync.sync();
    expect((await b.config.load()).blindModeDefault, isTrue);
    await pumpEventQueue();
    expect(heard, 1);
  });

  test('a model removed on one device is removed on the other', () async {
    await a.start();
    await b.start();
    final id = (await a.roster.loadRoster()).first.id;
    await a.roster.deleteModel(id);
    await a.sync.sync();
    expect(firestore.docs.containsKey('users/$ada/roster/$id'), isFalse);
    await b.sync.sync();
    expect((await b.roster.loadRoster()).map((m) => m.id), isNot(contains(id)));
  });

  test("each device keeps its own Gateway URLs, zoom and Erase this device's copy", () async {
    await a.config.save(
      (await a.config.load())
        ..localModelGatewayUrl = 'http://127.0.0.1:4190'
        ..zoomLevel = 2
        ..wipeLocalCopyOnSignOut = true,
    );
    await a.start();
    final sent = firestore.docs['users/$ada/settings/app']!;
    for (final key in deviceOnlySettings) {
      expect(sent.containsKey(key), isFalse, reason: key);
    }
    await b.start();
    final onB = await b.config.load();
    expect(onB.localModelGatewayUrl, AppConfig.defaultLocalModelGatewayUrl);
    expect(onB.zoomLevel, 0);
    expect(onB.wipeLocalCopyOnSignOut, isFalse);

    // A change elsewhere keeps this device's own settings.
    await b.config.save(onB..blindModeDefault = true);
    await b.sync.sync();
    await a.sync.sync();
    final onA = await a.config.load();
    expect(onA.blindModeDefault, isTrue);
    expect(onA.localModelGatewayUrl, 'http://127.0.0.1:4190');
    expect(onA.wipeLocalCopyOnSignOut, isTrue);
  });

  test('each device keeps its own Model Roster: which models are in it, and active', () async {
    final id = (await a.roster.loadRoster()).first.id;
    await a.roster.saveModel(
      (await a.roster.loadRoster()).first
        ..inRosterBar = true
        ..active = true,
    );
    await a.start();
    final sent = firestore.docs['users/$ada/roster/$id']!;
    for (final key in deviceOnlyRosterFields) {
      expect(sent.containsKey(key), isFalse, reason: key);
    }

    // Another device, which cannot reach the model, takes it out of its
    // roster and changes the model itself.
    await b.start();
    final onB = (await b.roster.loadRoster()).firstWhere((m) => m.id == id);
    await b.roster.saveModel(
      onB
        ..inRosterBar = false
        ..active = false
        ..temperature = 0.2,
    );
    await b.sync.sync();
    await a.sync.sync();
    final onA = (await a.roster.loadRoster()).firstWhere((m) => m.id == id);
    expect(onA.temperature, 0.2, reason: 'the model itself follows the user');
    expect(onA.inRosterBar, isTrue, reason: 'still in this device\'s roster');
    expect(onA.active, isTrue);

    // A model added on one device starts outside the other's roster.
    await a.roster.saveModel(
      RosterModel(id: 'new-model', name: 'New', provider: 'Test', llmType: LlmType.frontierSaas, inRosterBar: true),
    );
    await a.sync.sync();
    await b.sync.sync();
    final added = (await b.roster.loadRoster()).firstWhere((m) => m.id == 'new-model');
    expect(added.inRosterBar, isFalse);
    expect(added.active, isFalse);
  });

  test('offline, a change waits on the device, then is sent', () async {
    await a.start();
    firestore.offline = true;
    await a.config.save((await a.config.load())..voiceInputSeconds = 30);
    await a.sync.sync();
    expect(a.sync.status.value.state, FirestoreState.offline);
    expect(firestore.docs['users/$ada/settings/app']?['voiceInputSeconds'], isNot(30));
    firestore.offline = false;
    await a.sync.sync();
    expect(firestore.docs['users/$ada/settings/app']?['voiceInputSeconds'], 30);
  });

  test("when both devices change the same thing, the other device's change wins on both", () async {
    await a.start();
    await b.start();
    firestore.offline = true;
    await a.config.save((await a.config.load())..voiceInputSeconds = 30);
    await a.sync.sync();
    firestore.offline = false;
    await b.config.save((await b.config.load())..voiceInputSeconds = 60);
    await b.sync.sync();
    await a.sync.sync();
    expect((await a.config.load()).voiceInputSeconds, 60);
    expect((await b.config.load()).voiceInputSeconds, 60);
  });

  test("another account's configuration on this device is never sent", () async {
    await a.config.save(
      (await a.config.load())
        ..keybindings = {
          'mine': ['ctrl+m'],
        },
    );
    await a.start('grace-sub');
    a.sync.disconnect();
    await a.start(ada);
    expect(firestore.docs['users/$ada/settings/app']?['keybindings'], isNot(contains('mine')));
    expect((await a.config.load()).keybindings, isEmpty);
  });

  test('forgetting puts the copy back to a new user\'s, and the next sign-in takes Firestore\'s', () async {
    await a.config.save((await a.config.load())..blindModeDefault = true);
    await a.start();
    a.sync.disconnect();
    await a.sync.forget(ada);
    expect((await a.config.load()).blindModeDefault, isFalse);
    await a.start();
    expect((await a.config.load()).blindModeDefault, isTrue);
  });

  group('when Firestore cannot be used', () {
    test('a token without the datastore scope asks for access', () async {
      firestore.error = (
        code: 403,
        message: 'Request had insufficient authentication scopes.',
        reason: 'ACCESS_TOKEN_SCOPE_INSUFFICIENT',
      );
      await a.start();
      expect(a.sync.status.value.state, FirestoreState.accessNeeded);
    });

    test('the API turned off says so', () async {
      firestore.error = (code: 403, message: 'Cloud Firestore API has not been used', reason: 'SERVICE_DISABLED');
      await a.start();
      expect(a.sync.status.value.state, FirestoreState.notSetUp);
      expect(a.sync.status.value.message, contains('API is off'));
    });

    test('no database says so', () async {
      firestore.error = (code: 404, message: 'The database (default) does not exist for project alembra', reason: null);
      await a.start();
      expect(a.sync.status.value.state, FirestoreState.notSetUp);
      expect(a.sync.status.value.message, contains('no Firestore database'));
    });

    test('under Offline Lock no call is made until it is lifted', () async {
      a.sync.paused = true;
      await a.start();
      expect(firestore.requests, isEmpty);
      a.sync.paused = false;
      await a.sync.sync();
      expect(a.sync.status.value.state, FirestoreState.ready);
    });
  });

  test('the stand-in paths and the real ones name the same documents', () {
    expect(FirestorePaths.settings(ada), 'users/$ada/settings/app');
    expect(FirestorePaths.rosterModel(ada, 'm'), 'users/$ada/roster/m');
  });
}
