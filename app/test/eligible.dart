import 'package:alembra/domain/models.dart';

/// Provenance of a training-eligible model, for tests whose responses should
/// be paired (D122): a response without it is never the rejected side.
ResponseProvenance eligible([String name = 'Test model']) => ResponseProvenance(
  modelName: name,
  provider: 'test',
  llmType: LlmType.onDevice,
  governance: Governance.trainingEligible,
  temperature: 0.7,
  contextWindow: 8192,
);
