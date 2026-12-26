/// The real [GatewayClient] for On Device models (Consultation C2): their
/// answers come from the Local Model Gateway, which streams Ollama's. Every
/// other category still answers from [HttpGatewayClient.fallback], the sample
/// Gateway, until the cloud Gateway exists (Consultation K10). The same code
/// runs on web and desktop.
library;

import '../../domain/models.dart';
import '../repositories.dart';
import 'http_on_device_service.dart';

class HttpGatewayClient implements GatewayClient {
  HttpGatewayClient({required this.localModelGateway, required this.fallback});

  /// The Local Model Gateway, which serves On Device models.
  final HttpOnDeviceService localModelGateway;

  /// Answers for every other category, and the Distillation until C7.
  final GatewayClient fallback;

  /// Whether [model] is answered by the Local Model Gateway: an On Device
  /// model with an Ollama name.
  static bool servesLocally(RosterModel model) =>
      model.llmType == LlmType.onDevice && (model.providerModelId?.isNotEmpty ?? false);

  @override
  Stream<CompletionEvent> streamCompletion(RosterModel model, List<ChatMessage> messages) => servesLocally(model)
      ? localModelGateway.chat(
          model.providerModelId!,
          messages,
          systemPrompt: model.systemPrompt.trim().isEmpty ? null : model.systemPrompt,
          temperature: model.temperature,
          contextWindow: model.contextWindow,
          keepAlive: model.keepAlive,
        )
      : fallback.streamCompletion(model, messages);

  /// On Device answers are real; the others are the sample Gateway's.
  @override
  bool isSample(RosterModel model) => !servesLocally(model) && fallback.isSample(model);

  @override
  Stream<String> streamConsultation(String prompt, Map<String, String> responses) =>
      fallback.streamConsultation(prompt, responses);

  @override
  Future<HealthStatus> checkHealth(RosterModel model) => fallback.checkHealth(model);
}
