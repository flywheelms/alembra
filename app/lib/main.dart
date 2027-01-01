import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';

import 'app.dart';
import 'data/firestore/config_sync.dart';
import 'data/firestore/firestore_project.dart';
import 'data/auth/auth_service.dart';
import 'data/auth/configurable_auth.dart';
import 'data/auth/google_client_checker.dart';
import 'data/auth/google_auth.dart';
import 'data/auth/prefs_account_store.dart';
import 'data/drive/drive_client.dart';
import 'data/drive/drive_root.dart';
import 'data/local_model_gateway/http_gateway_client.dart';
import 'data/local_model_gateway/http_on_device_service.dart';
import 'data/local_model_gateway/launcher.dart';
import 'data/mock/mock_on_device.dart';
import 'data/mock/mock_knowledge_cloud.dart';
import 'data/mock/mock_repositories.dart';
import 'data/mock/review_sample_data.dart';
import 'data/mock/review_store.dart';
import 'data/openrouter_catalog.dart';
import 'data/repositories.dart';
import 'state/app_state.dart';
import 'version.dart';
import 'data/sync/drive_knowledge_cloud.dart';
import 'data/sync/local_database.dart';

/// The public preview at alembra.org/preview sets this, so it never reaches
/// for a Local Model Gateway: in a browser that would ask every visitor for
/// permission to reach their computer.
const sampleDataOnly = bool.fromEnvironment('ALEMBRA_SAMPLE_DATA');

/// Entry point. The app asks the user to sign in with Google first (D49).
/// A build without OAuth clients ([GoogleOAuthConfig.fromEnvironment]) opens
/// on Initial Setup, which walks the user through making one, or opens a
/// non-functional UX review. The public preview never signs in.
///
/// Every build but the public preview uses the real Local Model Gateway for
/// On Device models: the one the desktop build bundles and starts (step B7),
/// or the one at the URL in Settings. It never falls back to the sample one:
/// when nothing answers, the Local Device Doctor says so and shows how to fix
/// it. In a browser the first request can wait on Chrome's Local Network
/// Access prompt, so deciding by whether it answered in time would show sample
/// models to a user who had not clicked Allow yet. On Device models answer for
/// real (Consultation C2), and the sample On Device models, which name machines
/// that do not exist, leave the Model Library, as do the sample OpenRouter
/// Models. Other categories still answer with sample text (K10).
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Configuration (Model Library, settings) lives in one mock Firestore. It
  // and the sample Local Model Gateway are kept between launches.
  final sample = ReviewSampleData.open(await PrefsReviewStore.open());
  final firestore = sample.firestore;
  final config = MockConfigRepository(firestore: firestore);
  final mock = sample.onDevice;

  final url = (await config.load()).localModelGatewayUrl;
  final OnDeviceService onDevice;
  final GatewayClient gateway;
  final LocalModelGatewayLauncher launcher;
  if (!sampleDataOnly) {
    final http = HttpOnDeviceService(baseUrl: url);
    onDevice = http;
    gateway = HttpGatewayClient(localModelGateway: http, fallback: MockGatewayClient());
    launcher = bundledLocalModelGatewayLauncher() ?? const UnbundledLocalModelGatewayLauncher();
    sample.useRealData();
  } else {
    onDevice = mock;
    gateway = MockGatewayClient(onDeviceFailure: () => mock.onDeviceFailure);
    launcher = MockLocalModelGatewayLauncher(mock);
  }

  // The build's OAuth clients, or else the ones the user enters in Initial
  // Setup. The public preview never signs in (G6).
  final remembered = RememberedAccount(await PrefsAccountStore.open());
  final AuthService auth = sampleDataOnly
      ? const UnavailableAuth()
      : await ConfigurableAuth.open(
          build: const GoogleOAuthConfig.fromEnvironment(),
          store: await openOAuthClientStore(),
          create: (clients) => createGoogleAuth(clients, remembered),
        );

  runApp(
    AlembraApp(
      services: Services(
        gateway: gateway,
        onDevice: onDevice,
        launcher: launcher,
        roster: MockRosterRepository(firestore: firestore),
        // The user's own Preference Store in their Google Drive once they
        // sign in (step C4); the sample data until then, and in the preview.
        knowledgeCloud: sampleDataOnly
            ? MockKnowledgeCloudService()
            : DriveKnowledgeCloudService(
                openStore: openLocalStore,
                deleteStore: deleteLocalStore,
                deviceName: _deviceName(),
                fallback: MockKnowledgeCloudService(),
              ),
        training: MockTrainingService(),
        // Sample Google Cloud cost until Personal Knowledge Clouds exist (27.2).
        cloudCost: const MockCloudCostService(),
        // OpenRouter's public catalog suggests the models to add; the
        // preview keeps a fixed sample.
        openRouter: sampleDataOnly ? MockOpenRouterCatalog() : HttpOpenRouterCatalog(),
        memory: MockMemoryService(),
        stewardship: MockStewardshipRepository(),
        config: config,
        sampleData: sample,
        auth: auth,
        clientChecker: sampleDataOnly ? const NoClientCheck() : GoogleClientChecker(),
        // Settings and the Model Library follow the user through Firestore
        // in their own Google Cloud project (D75).
        configSync: sampleDataOnly
            ? null
            : ConfigSync(local: firestore, store: sample.store, resetLocal: sample.resetConfiguration),
        firestoreProject: sampleDataOnly ? null : await PrefsFirestoreProjectStore.open(),
        driveRoot: !sampleDataOnly
            ? DriveRoot(
                DriveClient(auth: auth),
                createdBy: {'app': 'Alembra $alembraVersion', 'platform': kIsWeb ? 'web' : defaultTargetPlatform.name},
              )
            : null,
        publicPreview: sampleDataOnly,
      ),
    ),
  );
}

/// This device's name in Drive records, such as `Web browser on Linux`.
String _deviceName() {
  final os = switch (defaultTargetPlatform) {
    TargetPlatform.linux => 'Linux',
    TargetPlatform.macOS => 'macOS',
    TargetPlatform.windows => 'Windows',
    TargetPlatform.android => 'Android',
    TargetPlatform.iOS => 'iOS',
    TargetPlatform.fuchsia => 'Fuchsia',
  };
  return kIsWeb ? 'Web browser on $os' : '$os desktop';
}
