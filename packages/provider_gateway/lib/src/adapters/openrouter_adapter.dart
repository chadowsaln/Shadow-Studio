import 'package:openai_dart/openai_dart.dart' as sdk;
import 'package:shadow_contracts/shadow_contracts.dart';

import '../credential_store.dart';
import '../http_provider_transport.dart';
import '../provider_exception.dart';
import '../provider_transport.dart';
import 'adapter_utils.dart';
import 'openai_compatible.dart';

/// OpenRouter is OpenAI-compatible; capabilities vary per model.
///
/// Generation runs through `openai_dart` against OpenRouter's compatible
/// endpoint. Catalog discovery stays on the gateway transport because the
/// OpenAI schema drops OpenRouter's catalog-only fields (`name`,
/// `context_length`) that the model picker needs.
class OpenRouterAdapter implements AIProvider {
  OpenRouterAdapter({
    ProviderTransport? transport,
    CredentialStore? credentialStore,
    Uri? baseUri,
    this.defaultTimeout = const Duration(seconds: 60),
  }) : _transport = transport ?? HttpClientProviderTransport(),
       _credentials = ProviderCredentialResolver(
         credentialStore ?? InMemoryCredentialStore(),
       ),
       _baseUri = baseUri ?? Uri.parse('https://openrouter.ai/api/v1');

  static const provider = 'openrouter';
  final ProviderTransport _transport;
  final ProviderCredentialResolver _credentials;
  final Uri _baseUri;
  final Duration defaultTimeout;

  @override
  String get id => provider;
  @override
  String get displayName => 'OpenRouter';
  @override
  Set<ProviderFeature> get features => const {
    ProviderFeature.textGeneration,
    ProviderFeature.streaming,
    ProviderFeature
        .toolCalling, // per-model in reality; detected via model entry
    ProviderFeature.vision,
    ProviderFeature.jsonMode,
  };

  static const _models = <AIModel>[
    AIModel(
      id: 'openai/gpt-4o-mini',
      providerId: provider,
      displayName: 'OpenAI GPT-4o mini (via OpenRouter)',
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
      id: 'anthropic/claude-3.5-sonnet',
      providerId: provider,
      displayName: 'Claude 3.5 Sonnet (via OpenRouter)',
      features: {
        ProviderFeature.textGeneration,
        ProviderFeature.streaming,
        ProviderFeature.toolCalling,
        ProviderFeature.vision,
      },
      contextWindowTokens: 200000,
    ),
  ];

  /// The UI may accept the bare `https://openrouter.ai` host or the canonical
  /// `/api/v1` endpoint. The SDK needs a base URI that already includes the API
  /// version, so normalize before either path builds a URL from it.
  Uri get _apiBase => _baseUri.path.isEmpty || _baseUri.path == '/'
      ? _baseUri.replace(path: '/api/v1')
      : _baseUri;

  @override
  Future<List<AIModel>> getModels({required CancellationToken cancel}) async {
    final key = await _credentials.requireApiKey(id);
    final uri = resolveProviderEndpoint(_apiBase, 'models');
    final response = await _transport
        .send(
          method: 'GET',
          uri: uri,
          headers: <String, String>{'Authorization': 'Bearer $key'},
          body: null,
          stream: false,
          timeout: defaultTimeout,
          cancel: cancel,
        )
        .first;
    cancel.throwIfCancelled();
    if (response is! Map || response['data'] is! List) {
      throw ProviderGatewayException(
        code: ShadowErrorCode.providerStreamBroken,
        message: 'OpenRouter model catalog response is malformed',
        retryable: false,
        providerId: id,
      );
    }
    final result = <AIModel>[];
    for (final item in response['data'] as List) {
      if (item is! Map || item['id'] is! String) continue;
      final context = item['context_length'] is int
          ? item['context_length'] as int
          : null;
      result.add(
        AIModel(
          id: item['id'] as String,
          providerId: id,
          displayName: (item['name'] as String?) ?? (item['id'] as String),
          features: const {
            ProviderFeature.textGeneration,
            ProviderFeature.streaming,
          },
          contextWindowTokens: context,
        ),
      );
    }
    return result.isEmpty ? _models : result;
  }

  @override
  Stream<AIStreamEvent> stream({
    required AIRequest request,
    required CancellationToken cancel,
  }) async* {
    final sdkClient = openAiCompatibleClient(
      providerId: id,
      apiKey: await _credentials.requireApiKey(id),
      baseUri: _apiBase,
      transport: _transport,
      cancel: cancel,
      timeout: defaultTimeout,
      beta: null, // OpenRouter does not accept OpenAI's beta header
    );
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
      final wrapped = unwrapGatewayError(e.body, providerId: id);
      if (wrapped != null) throw wrapped;
      throw AdapterHttp.fromStatus(
        e.code ?? 500,
        providerId: id,
        message: e.message,
      );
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
}
