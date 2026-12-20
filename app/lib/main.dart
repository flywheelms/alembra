import 'package:flutter/material.dart';

import 'app.dart';
import 'data/mock/mock_firestore.dart';
import 'data/mock/mock_on_device.dart';
import 'data/mock/mock_repositories.dart';
import 'state/app_state.dart';

/// Entry point for the UX review build: every repository is a mock.
void main() {
  // Configuration (Model Inventory, settings) lives in one mock Firestore.
  final firestore = seededMockFirestore();
  final onDevice = MockOnDeviceService();
  runApp(
    AlembraApp(
      services: Services(
        gateway: MockGatewayClient(),
        onDevice: onDevice,
        launcher: MockLocalModelGatewayLauncher(onDevice),
        roster: MockRosterRepository(firestore: firestore),
        consultations: MockConsultationRepository(),
        preferences: MockPreferenceRepository(),
        training: MockTrainingService(),
        memory: MockMemoryService(),
        stewardship: MockStewardshipRepository(),
        config: MockConfigRepository(firestore: firestore),
      ),
    ),
  );
}
