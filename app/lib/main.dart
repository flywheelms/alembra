import 'package:flutter/material.dart';

import 'app.dart';
import 'data/mock/mock_repositories.dart';
import 'state/app_state.dart';

/// Entry point for the UX review build: every repository is a mock.
void main() {
  runApp(
    AlembraApp(
      services: Services(
        gateway: MockGatewayClient(),
        roster: MockRosterRepository(),
        consultations: MockConsultationRepository(),
        preferences: MockPreferenceRepository(),
        training: MockTrainingService(),
        memory: MockMemoryService(),
        stewardship: MockStewardshipRepository(),
        config: MockConfigRepository(),
      ),
    ),
  );
}
