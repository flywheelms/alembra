import 'package:alembra/data/mock/mock_repositories.dart';
import 'package:alembra/state/app_state.dart';

/// Mock services with fast timings for tests.
Services fastServices() => Services(
  gateway: MockGatewayClient(tokenInterval: const Duration(milliseconds: 1)),
  roster: MockRosterRepository(),
  consultations: MockConsultationRepository(),
  preferences: MockPreferenceRepository(),
  training: MockTrainingService(stepInterval: const Duration(milliseconds: 1)),
  memory: MockMemoryService(),
  stewardship: MockStewardshipRepository(),
  config: MockConfigRepository(),
);
