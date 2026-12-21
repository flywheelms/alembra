import 'package:flutter/material.dart';

import 'app.dart';
import 'data/local_model_gateway/http_on_device_service.dart';
import 'data/local_model_gateway/launcher.dart';
import 'data/mock/mock_on_device.dart';
import 'data/mock/mock_repositories.dart';
import 'data/mock/review_sample_data.dart';
import 'data/mock/review_store.dart';
import 'data/repositories.dart';
import 'state/app_state.dart';

/// The sample-data build at alembra.org/app sets this, so it never reaches
/// for a Local Model Gateway: in a browser that would ask every visitor for
/// permission to reach their computer.
const sampleDataOnly = bool.fromEnvironment('ALEMBRA_SAMPLE_DATA');

/// Entry point. Every repository is a mock except On Device models, which use
/// the real Local Model Gateway when the desktop build bundles one (the app
/// starts it, step B7) or one answers at the URL in Settings. With the real
/// one, the sample On Device models, which name machines that do not exist,
/// leave the Model Inventory.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Configuration (Model Inventory, settings) lives in one mock Firestore. It
  // and the sample Local Model Gateway are kept between launches.
  final sample = ReviewSampleData.open(await PrefsReviewStore.open());
  final firestore = sample.firestore;
  final config = MockConfigRepository(firestore: firestore);
  final mock = sample.onDevice;

  final url = (await config.load()).localModelGatewayUrl;
  final OnDeviceService onDevice;
  final LocalModelGatewayLauncher launcher;
  final bundled = sampleDataOnly ? null : bundledLocalModelGatewayLauncher();
  if (bundled != null || (!sampleDataOnly && await HttpOnDeviceService.answers(url))) {
    onDevice = HttpOnDeviceService(baseUrl: url);
    launcher = bundled ?? const UnbundledLocalModelGatewayLauncher();
    sample.useRealDevice();
  } else {
    onDevice = mock;
    launcher = MockLocalModelGatewayLauncher(mock);
  }

  runApp(
    AlembraApp(
      services: Services(
        // Answers from On Device models are still sample text: inference
        // through the Gateway comes later.
        gateway: MockGatewayClient(onDeviceFailure: () => identical(onDevice, mock) ? mock.onDeviceFailure : null),
        onDevice: onDevice,
        launcher: launcher,
        roster: MockRosterRepository(firestore: firestore),
        consultations: MockConsultationRepository(),
        preferences: MockPreferenceRepository(),
        training: MockTrainingService(),
        memory: MockMemoryService(),
        stewardship: MockStewardshipRepository(),
        config: config,
        sampleData: sample,
      ),
    ),
  );
}
