import 'package:openai_dart/openai_dart.dart' as sdk;
import 'package:shadow_contracts/shadow_contracts.dart';

import '../credential_store.dart';
import '../http_provider_transport.dart';
import '../provider_exception.dart';
import '../provider_transport.dart';
import 'adapter_utils.dart';
import 'openai_compatible.dart';

/// OpenAI provider backed by the community `openai_dart` SDK.
///
/// The SDK owns request/response schemas and SSE decoding; the gateway
/// transport underneath it owns credentials, timeouts, cancellation and
/// retries, so adapter behavior stays identical to the historical raw-HTTP
/// implementation.
class OpenAIAdapter implements AIProvider {
  OpenAIAdapter({
    ProviderTransport? transport,
    CredentialStore? credentialStore,
    Uri? baseUri,
    this.defaultTimeout = const Duration(seconds: 60),
  }) : _transport = transport ?? HttpClientProviderTransport(),
       _credentials = ProviderCredentialResolver(
         credentialStore ?? InMemoryCredentialStore(),
       ),
       _baseUri = baseUri ?? Uri.parse('https://api.openai.com/v1');

  static const provider = 'openai';
  final ProviderTransport _transport;
  final ProviderCredentialResolver _credentials;
  final Uri _baseUri;
  final Duration defaultTimeout;

  @override
  String get id => provider;
  @override
  String get displayName => 'OpenAI';
  @override
  Set<ProviderFeature> get features => const {
    ProviderFeature.textGeneration,
    ProviderFeature.streaming,
    ProviderFeature.toolCalling,
    ProviderFeature.structuredOutput,
    ProviderFeature.vision,
    ProviderFeature.jsonMode,
    ProviderFeature.promptCaching,
  };

  /// Curated catalog, deliberately not a live `/models` call.
  ///
  /// The router resolves capabilities from this list before every request, so a
  /// network round-trip here would gate each run on a second request and make an
  /// offline or odd catalog response fail the run itself.
  static const _models = <AIModel>[
    AIModel(
      id: 'gpt-4o',
      providerId: provider,
      displayName: 'GPT-4o',
      features: {
        ProviderFeature.textGeneration,
        ProviderFeature.streaming,
        ProviderFeature.toolCalling,
        ProviderFeature.vision,
        ProviderFeature.jsonMode,
      },
      contextWindowTokens: 128000,
    ),
    AIModel(
      id: 'gpt-4o-mini',
      providerId: provider,
      displayName: 'GPT-4o mini',
      features: {
        ProviderFeature.textGeneration,
        ProviderFeature.streaming,
        ProviderFeature.toolCalling,
        ProviderFeature.vision,
        ProviderFeature.jsonMode,
      },
      contextWindowTokens: 128000,
    ),
  ];

  @override
  Future<List<AIModel>> getModels({required CancellationToken cancel}) async =>
      _models;

  @override
  Stream<AIStreamEvent> stream({
    required AIRequest request,
    required CancellationToken cancel,
  }) async* {
    final sdkClient = await _client(cancel);
    try {
      final events = sdkClient.createChatCompletionStream(
        request: sdk.CreateChatCompletionRequest(
          model: sdk.ChatCompletionModel.modelId(request.model),
          messages: openAiChatMessages(request),
          temperature: request.temperature,
          maxTokens: request.maxOutputTokens,
          tools: openAiChatTools(request),
        ),
      );
      await for (final event in openAiChatStreamEvents(
        events,
        providerId: id,
      )) {
        cancel.throwIfCancelled();
        yield event;
      }
    } on sdk.OpenAIClientException catch (e) {
      throw _error(e);
    } on ProviderGatewayException {
      rethrow;
    } on CancelledException catch (e) {
      throw ProviderCancelledException(providerId: id, reason: e.reason);
    } catch (e) {
      throw normalizeTransportError(e, providerId: id);
    } finally {
      sdkClient.endSession();
    }
  }

  Future<sdk.OpenAIClient> _client(CancellationToken cancel) async =>
      openAiCompatibleClient(
        providerId: id,
        apiKey: await _credentials.requireApiKey(id),
        baseUri: _baseUri,
        transport: _transport,
        cancel: cancel,
        timeout: defaultTimeout,
      );

  ProviderGatewayException _error(sdk.OpenAIClientException e) {
    final wrapped = unwrapGatewayError(e.body, providerId: id);
    if (wrapped != null) return wrapped;
    return AdapterHttp.fromStatus(
      e.code ?? 500,
      providerId: id,
      message: e.message,
    );
  }
}
