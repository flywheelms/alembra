// Google Drive access and the Alembra folder (G1), against a FakeDrive:
// finding the folder by its tag, creating it when it does not exist, two
// devices creating it at once, and Drive's failures.

import 'dart:convert';

import 'package:alembra/data/auth/auth_service.dart';
import 'package:alembra/data/drive/drive_client.dart';
import 'package:alembra/data/drive/drive_root.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_drive.dart';

/// Hands out [tokens] in turn; null means Google needs the user.
class TokenAuth implements AuthService {
  TokenAuth([List<String?>? tokens]) : tokens = tokens ?? ['ya29.good'];

  final List<String?> tokens;
  String? _current;
  var dropped = 0;
  var interactive = 0;
  Object? error;

  @override
  bool get available => true;

  @override
  Future<String?> accessToken({bool interactive = false}) async {
    if (interactive) this.interactive++;
    if (error case final e?) throw e;
    return _current ??= tokens.length > 1 ? tokens.removeAt(0) : tokens.first;
  }

  @override
  void dropAccessToken() {
    dropped++;
    _current = null;
  }

  @override
  Future<GoogleAccount?> restore() async => null;

  @override
  Future<GoogleAccount> signIn() => throw UnimplementedError();

  @override
  void cancelSignIn() {}

  @override
  Future<void> signOut() async {}
}

const device = {'app': 'Alembra 0.1.3', 'platform': 'linux'};

void main() {
  late FakeDrive drive;
  late TokenAuth auth;

  DriveClient client() => DriveClient(auth: auth, http: Dio()..httpClientAdapter = drive, sleep: (_) async {});
  DriveRoot root() => DriveRoot(client(), createdBy: device, now: () => DateTime.utc(2026, 12, 24, 9));

  setUp(() {
    drive = FakeDrive();
    auth = TokenAuth();
  });

  group('the Alembra folder', () {
    test('is created in My Drive when it does not exist, with alembra.json', () async {
      final folder = await root().ensure();

      expect(folder.name, 'Alembra');
      expect(folder.isFolder, isTrue);
      expect(folder.webViewLink, 'https://drive.google.com/drive/folders/${folder.id}');
      final made = drive.files[folder.id]!;
      expect(made.parents, ['root']);
      expect(made.appProperties, {'alembraRoot': '1'});

      final manifest = drive.childrenOf(folder.id).single;
      expect(manifest.name, 'alembra.json');
      expect(manifest.mimeType, 'application/json');
      expect(manifest.appProperties, {'kind': 'manifest'});
      expect(jsonDecode(manifest.content!), {
        'format': 'alembra',
        'schemaVersion': 1,
        'createdAt': '2026-12-24T09:00:00.000Z',
        'createdBy': device,
      });
      expect(drive.requests.first.headers['Authorization'], 'Bearer ya29.good');
    });

    test('is found again, not created twice', () async {
      final first = await root().ensure();
      final second = await root().ensure();
      expect(second.id, first.id);
      expect(drive.roots(), hasLength(1));
    });

    test('is found by its tag after the user renames or moves it', () async {
      final first = await root().ensure();
      final projects = drive.add(name: 'Projects');
      drive.files[first.id]!
        ..name = 'My AI notes'
        ..parents = [projects.id];
      final again = await root().ensure();
      expect(again.id, first.id);
      expect(again.name, 'My AI notes');
      expect(drive.roots(), hasLength(1));
    });

    test('a folder merely named Alembra is not it; one in the Trash is replaced', () async {
      final lookalike = drive.add(name: 'Alembra');
      final trashed = drive.add(name: 'Alembra', appProperties: {'alembraRoot': '1'})..trashed = true;
      final folder = await root().ensure();
      expect(folder.id, isNot(anyOf(lookalike.id, trashed.id)));
      expect(drive.roots().single.id, folder.id);
    });

    test('two devices creating it at once end with one: the older', () async {
      // Another device creates its folder while this one creates its own.
      var raced = false;
      drive.beforeList = () {
        if (raced || drive.roots().isEmpty) return;
        raced = true;
        final other = drive.add(
          name: 'Alembra',
          appProperties: {'alembraRoot': '1'},
          createdTime: DateTime.utc(2026, 12, 24, 9, 59),
        );
        drive.add(name: 'alembra.json', mimeType: 'application/json', parents: [other.id]);
      };
      // This device's folder holds a record by the time it sees the other.
      final folder = await root().ensure();

      final winner = drive.roots().single;
      expect(folder.id, winner.id);
      expect(winner.createdTime, DateTime.utc(2026, 12, 24, 9, 59));
      expect(drive.childrenOf(winner.id).map((f) => f.name), ['alembra.json'], reason: 'one manifest');
      expect(drive.files.values.where((f) => f.trashed && f.appProperties['alembraRoot'] == '1'), hasLength(1));
    });

    test('the losing device moves its files into the winner, then trashes its folder', () async {
      late FakeFile theirs;
      drive.beforeList = () {
        final mine = drive.roots().singleOrNull;
        if (mine == null || drive.roots().length > 1) return;
        // By the time this device looks again, it has a file of its own,
        // and an older folder from another device has appeared.
        drive.add(name: 'devices', parents: [mine.id]);
        theirs = drive.add(
          name: 'Alembra',
          appProperties: {'alembraRoot': '1'},
          createdTime: DateTime.utc(2026, 12, 24, 9),
        );
      };
      final folder = await root().ensure();

      expect(folder.id, theirs.id);
      expect(drive.roots().single.id, theirs.id);
      expect(drive.childrenOf(theirs.id).map((f) => f.name), ['devices']);
      final lost = drive.files.values.singleWhere((f) => f.trashed && f.appProperties['alembraRoot'] == '1');
      expect(
        drive.files.values.where((f) => f.parents.contains(lost.id)).map((f) => (f.name, f.trashed)),
        [('alembra.json', true)],
        reason: 'its manifest stays behind, in the Trash with it',
      );
    });

    test('of two existing folders the older is used, with the smaller id on a tie', () async {
      final at = DateTime.utc(2026, 12, 24, 8);
      drive.add(id: 'b', name: 'Alembra', appProperties: {'alembraRoot': '1'}, createdTime: at);
      drive.add(id: 'a', name: 'Alembra', appProperties: {'alembraRoot': '1'}, createdTime: at);
      drive.add(
        id: 'c',
        name: 'Alembra',
        appProperties: {'alembraRoot': '1'},
        createdTime: at.add(const Duration(hours: 1)),
      );
      expect((await root().ensure()).id, 'a');
    });
  });

  group('Drive access', () {
    test('a refused token is renewed once', () async {
      auth = TokenAuth(['ya29.stale', 'ya29.good']);
      drive.token = 'ya29.good';
      await root().ensure();
      expect(auth.dropped, 1);
      expect(drive.roots(), hasLength(1));
    });

    test('no token means Google needs the user', () async {
      auth = TokenAuth([null]);
      await expectLater(root().ensure(), throwsA(isA<DriveAccessNeeded>()));
      expect(drive.requests, isEmpty);
    });

    test('a token refused again means Google needs the user', () async {
      auth = TokenAuth(['ya29.revoked']);
      await expectLater(root().ensure(), throwsA(isA<DriveAccessNeeded>()));
      expect(auth.dropped, 1);
    });

    test('no network, or Google unreachable for a new token, is offline', () async {
      drive.failures.add(null);
      await expectLater(root().ensure(), throwsA(isA<DriveUnreachable>()));
      auth.error = const SignInException('Google cannot be reached.');
      await expectLater(root().ensure(), throwsA(isA<DriveUnreachable>()));
    });

    test('rate limits and server errors are tried again with backoff', () async {
      final waits = <Duration>[];
      drive.failures.addAll([(429, null), (403, 'rateLimitExceeded'), (503, null)]);
      final folder = await DriveRoot(
        DriveClient(auth: auth, http: Dio()..httpClientAdapter = drive, sleep: (d) async => waits.add(d)),
        createdBy: device,
      ).ensure();
      expect(folder.name, 'Alembra');
      expect(waits, const [Duration(milliseconds: 500), Duration(seconds: 1), Duration(seconds: 2)]);
    });

    test('a full Drive, or a refusal, says so and is not retried', () async {
      drive.failures.add((403, 'storageQuotaExceeded'));
      await expectLater(
        root().ensure(),
        throwsA(isA<DriveFailure>().having((e) => e.message, 'message', 'Your Google Drive is full.')),
      );
      drive.failures.addAll([(403, 'insufficientFilePermissions')]);
      await expectLater(
        root().ensure(),
        throwsA(isA<DriveFailure>().having((e) => e.reason, 'reason', 'insufficientFilePermissions')),
      );
      // A Google Workspace administrator turned Drive off for apps like Alembra.
      drive.failures.add((403, 'domainPolicy'));
      await expectLater(
        root().ensure(),
        throwsA(isA<DriveFailure>().having((e) => e.message, 'message', contains('Workspace administrator'))),
      );
    });

    test('rate limits that do not clear fail after the retries', () async {
      drive.failures.addAll([for (var i = 0; i < 4; i++) (429, null)]);
      await expectLater(root().ensure(), throwsA(isA<DriveFailure>().having((e) => e.status, 'status', 429)));
    });
  });
}
