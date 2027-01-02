/// The real [GatewayClient] for On Device models (Consultation C2) and
/// OpenRouter Models (D124): their answers come from the Local Model Gateway,
/// which streams Ollama's, or calls the hosted model directly with its
/// provider's key or through OpenRouter. Knowledge Clouds still answer from
/// [HttpGatewayClient.fallback], the sample Gateway, until the cloud Gateway
/// exists (Consultation K10). The same code runs on web and desktop.
library;

import '../../domain/models.dart';
import '../repositories.dart';
import 'http_on_device_service.dart';

class HttpGatewayClient implements GatewayClient {
  HttpGatewayClient({required this.localModelGateway, required this.fallback});

  /// The Local Model Gateway, which serves On Device models.
  final HttpOnDeviceService localModelGateway;

  /// Answers for every other category, and their Distillations.
  final GatewayClient fallback;

  /// Whether [model] is answered by the Local Model Gateway: an On Device
  /// model with an Ollama name.
  static bool servesLocally(RosterModel model) =>
      model.llmType == LlmType.onDevice && (model.providerModelId?.isNotEmpty ?? false);

  /// Whether [model] is a hosted model the Local Model Gateway reaches: an
  /// OpenRouter Model named by its OpenRouter ID (`maker/model`).
  static bool servesHosted(RosterModel model) =>
      model.llmType == LlmType.frontierSaas && (model.providerModelId?.contains('/') ?? false);

  @override
  Stream<CompletionEvent> streamCompletion(RosterModel model, List<ChatMessage> messages) => servesHosted(model)
      ? localModelGateway.hostedChat(
          model.providerModelId!,
          messages,
          systemPrompt: rosterSystemPrompt(model.systemPrompt),
          temperature: model.temperature,
        )
      : servesLocally(model)
      ? localModelGateway.chat(
          model.providerModelId!,
          messages,
          systemPrompt: rosterSystemPrompt(model.systemPrompt),
          temperature: model.temperature,
          contextWindow: model.contextWindow,
          keepAlive: model.keepAlive,
        )
      : fallback.streamCompletion(model, messages);

  /// On Device and hosted answers are real; the others are the sample Gateway's.
  @override
  bool isSample(RosterModel model) => !servesLocally(model) && !servesHosted(model) && fallback.isSample(model);

  /// An On Device model distills through the Local Model Gateway, with the
  /// Distillation Configuration's system message and runtime parameters in
  /// place of its own (D70), and the turn's images when it can see them
  /// (D93); any other model still distills in the sample Gateway.
  @override
  Stream<CompletionEvent> streamDistillation(RosterModel model, DistillationRequest request) => servesHosted(model)
      ? localModelGateway.hostedChat(
          model.providerModelId!,
          [ChatMessage(ChatRole.user, request.userMessage, images: request.images)],
          systemPrompt: request.systemMessage,
          temperature: request.temperature,
          topP: request.topP,
          maxTokens: request.maxOutputTokens,
        )
      : servesLocally(model)
      ? localModelGateway.chat(
          model.providerModelId!,
          [ChatMessage(ChatRole.user, request.userMessage, images: request.images)],
          systemPrompt: request.systemMessage,
          temperature: request.temperature,
          topP: request.topP,
          maxTokens: request.maxOutputTokens,
          contextWindow: model.contextWindow,
          keepAlive: model.keepAlive,
        )
      : fallback.streamDistillation(model, request);

  /// A hosted model is healthy when a key reaches it, and unreachable when
  /// none does or the Local Model Gateway cannot say.
  @override
  Future<HealthStatus> checkHealth(RosterModel model) async {
    if (!servesHosted(model)) return fallback.checkHealth(model);
    try {
      final route = await localModelGateway.hostedRoute(model.providerModelId!);
      return route.kind == HostedRouteKind.none ? HealthStatus.unreachable : HealthStatus.healthy;
    } catch (_) {
      return HealthStatus.unreachable;
    }
  }
}
