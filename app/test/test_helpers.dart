import 'package:alembra/data/mock/mock_firestore.dart';
import 'package:alembra/data/mock/mock_on_device.dart';
import 'package:alembra/data/mock/mock_repositories.dart';
import 'package:alembra/state/app_state.dart';

/// Mock services with fast timings for tests. Pass [firestore] to share
/// configuration between app instances.
Services fastServices({MockFirestore? firestore}) {
  final db = firestore ?? seededMockFirestore();
  final onDevice = MockOnDeviceService(stepInterval: const Duration(milliseconds: 1));
  return Services(
    gateway: MockGatewayClient(tokenInterval: const Duration(milliseconds: 1)),
    onDevice: onDevice,
    launcher: MockLocalModelGatewayLauncher(onDevice, stepInterval: const Duration(milliseconds: 1)),
    roster: MockRosterRepository(firestore: db),
    consultations: MockConsultationRepository(),
    preferences: MockPreferenceRepository(),
    training: MockTrainingService(stepInterval: const Duration(milliseconds: 1)),
    memory: MockMemoryService(),
    stewardship: MockStewardshipRepository(),
    config: MockConfigRepository(firestore: db),
  );
}
