import 'package:flutter/material.dart';

import 'app.dart';
import 'data/mock/mock_on_device.dart';
import 'data/mock/mock_repositories.dart';
import 'data/mock/review_sample_data.dart';
import 'data/mock/review_store.dart';
import 'state/app_state.dart';

/// Entry point for the UX review build: every repository is a mock.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Configuration (Model Inventory, settings) lives in one mock Firestore. It
  // and the sample Local Model Gateway are kept between launches.
  final sample = ReviewSampleData.open(await PrefsReviewStore.open());
  final firestore = sample.firestore;
  final onDevice = sample.onDevice;
  runApp(
    AlembraApp(
      services: Services(
        gateway: MockGatewayClient(onDeviceFailure: () => onDevice.onDeviceFailure),
        onDevice: onDevice,
        launcher: MockLocalModelGatewayLauncher(onDevice),
        roster: MockRosterRepository(firestore: firestore),
        consultations: MockConsultationRepository(),
        preferences: MockPreferenceRepository(),
        training: MockTrainingService(),
        memory: MockMemoryService(),
        stewardship: MockStewardshipRepository(),
        config: MockConfigRepository(firestore: firestore),
        sampleData: sample,
      ),
    ),
  );
}
