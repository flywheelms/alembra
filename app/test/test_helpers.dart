import 'package:alembra/data/auth/auth_service.dart';
import 'package:alembra/data/firestore/config_sync.dart';
import 'package:alembra/data/firestore/firestore_project.dart';
import 'package:alembra/data/drive/drive_root.dart';
import 'package:alembra/data/mock/mock_firestore.dart';
import 'package:alembra/data/mock/mock_on_device.dart';
import 'package:alembra/data/mock/mock_knowledge_cloud.dart';
import 'package:alembra/data/mock/mock_repositories.dart';
import 'package:alembra/data/mock/review_sample_data.dart';
import 'package:alembra/data/mock/review_store.dart';
import 'package:alembra/data/openrouter_catalog.dart';
import 'package:alembra/data/repositories.dart';
import 'package:alembra/state/app_state.dart';
import 'package:dio/dio.dart';

/// Mock services with fast timings for tests. Pass [firestore] to share
/// configuration between app instances, or [store] to keep the review
/// build's sample data in it, as the review build does between launches.
/// The app is signed in ([SignedInAuth]) unless [auth] says otherwise; pass
/// [publicPreview] for alembra.org/app.
Services fastServices({
  MockFirestore? firestore,
  ReviewStore? store,
  AuthService auth = const SignedInAuth(),
  OAuthClientChecker clientChecker = const NoClientCheck(),
  DriveRoot? driveRoot,
  bool publicPreview = false,
  KnowledgeCloudService? knowledgeCloud,
  CloudCostService cloudCost = const MockCloudCostService(now: testNow),
  ConfigSync? Function(MockFirestore local, ReviewStore store)? configSync,
  FirestoreProjectStore? firestoreProject,
  Dio? firestoreHttp,
  OpenRouterCatalog? openRouter,
}) {
  var onDevice = MockOnDeviceService(stepInterval: const Duration(milliseconds: 1));
  var db = firestore ?? seededMockFirestore();
  ReviewSampleData? sample;
  if (store != null) {
    sample = ReviewSampleData.open(store, onDevice: onDevice);
    db = sample.firestore;
    onDevice = sample.onDevice;
  }
  return Services(
    gateway: MockGatewayClient(
      tokenInterval: const Duration(milliseconds: 1),
      onDeviceFailure: () => onDevice.onDeviceFailure,
    ),
    onDevice: onDevice,
    launcher: MockLocalModelGatewayLauncher(onDevice, stepInterval: const Duration(milliseconds: 1)),
    roster: MockRosterRepository(firestore: db),
    knowledgeCloud: knowledgeCloud ?? MockKnowledgeCloudService(),
    training: MockTrainingService(stepInterval: const Duration(milliseconds: 1)),
    memory: MockMemoryService(),
    stewardship: MockStewardshipRepository(),
    config: MockConfigRepository(firestore: db),
    sampleData: sample,
    auth: auth,
    clientChecker: clientChecker,
    driveRoot: driveRoot,
    configSync: configSync?.call(db, store ?? MemoryReviewStore()),
    firestoreProject: firestoreProject,
    firestoreHttp: firestoreHttp,
    publicPreview: publicPreview,
    cloudCost: cloudCost,
    openRouter: openRouter ?? MockOpenRouterCatalog(),
  );
}

/// A fixed time for the sample cloud cost: halfway through December 2026,
/// when \$63 a month comes to \$30.48 so far.
DateTime testNow() => DateTime(2026, 12, 16);

/// Already signed in, as most tests start: the app opens on the workbench.
class SignedInAuth implements AuthService {
  const SignedInAuth();

  static const account = GoogleAccount(id: 'test-user', email: 'tester@example.com', name: 'Test User');

  @override
  bool get available => true;

  @override
  Future<GoogleAccount?> restore() async => account;

  @override
  Future<GoogleAccount> signIn() async => account;

  @override
  void cancelSignIn() {}

  @override
  Future<String?> accessToken({bool interactive = false}) async => null;

  @override
  void dropAccessToken() {}

  @override
  Future<void> signOut() async {}
}
