import 'package:google_generative_ai/google_generative_ai.dart' as gg;
import 'package:shadow_contracts/shadow_contracts.dart';

import '../credential_store.dart';
import '../http_provider_transport.dart';
import '../provider_exception.dart';
import '../provider_transport.dart';
import '../transport_http_client.dart';

/// Google Gemini provider backed by Google's `google_generative_ai` SDK.
///
/// The SDK owns content/part schemas and SSE decoding. Its constructor hard
/// codes the public API host, so the gateway transport bridge rewrites the SDK's
/// request URI onto the configured [baseUri] before it leaves the process.
class GeminiAdapter implements AIProvider {
  GeminiAdapter({
    ProviderTransport? transport,
    CredentialStore? credentialStore,
    Uri? baseUri,
    this.defaultTimeout = const Duration(seconds: 60),
  }) : _transport = transport ?? HttpClientProviderTransport(),
       _credentials = ProviderCredentialResolver(
         credentialStore ?? InMemoryCredentialStore(),
       ),
       _baseUri =
           baseUri ??
           Uri.parse('https://generativelanguage.googleapis.com/v1beta');

  static const provider = 'gemini';

  /// Path prefix the SDK adds before the model segment.
  static const _sdkBasePath = '/v1beta';

  final ProviderTransport _transport;
  final ProviderCredentialResolver _credentials;
  final Uri _baseUri;
  final Duration defaultTimeout;

  @override
  String get id => provider;
  @override
  String get displayName => 'Google Gemini';
  @override
  Set<ProviderFeature> get features => const {
    ProviderFeature.textGeneration,
    ProviderFeature.streaming,
    ProviderFeature.toolCalling,
    ProviderFeature.vision,
    ProviderFeature.jsonMode,
    ProviderFeature.promptCaching,
  };

  static const _models = <AIModel>[
    AIModel(
      id: 'gemini-1.5-pro',
      providerId: provider,
      displayName: 'Gemini 1.5 Pro',
      features: {
        ProviderFeature.textGeneration,
        ProviderFeature.streaming,
        ProviderFeature.toolCalling,
        ProviderFeature.vision,
        ProviderFeature.jsonMode,
      },
      contextWindowTokens: 2000000,
    ),
    AIModel(
      id: 'gemini-1.5-flash',
      providerId: provider,
      displayName: 'Gemini 1.5 Flash',
      features: {
        ProviderFeature.textGeneration,
        ProviderFeature.streaming,
        ProviderFeature.toolCalling,
        ProviderFeature.vision,
        ProviderFeature.jsonMode,
      },
      contextWindowTokens: 1000000,
    ),
    AIModel(
      id: 'gemini-2.0-flash',
      providerId: provider,
      displayName: 'Gemini 2.0 Flash',
      features: {
        ProviderFeature.textGeneration,
        ProviderFeature.streaming,
        ProviderFeature.toolCalling,
        ProviderFeature.vision,
        ProviderFeature.jsonMode,
      },
      contextWindowTokens: 1000000,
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
    final key = await _credentials.requireApiKey(id);
    final system = request.messages
        .where((message) => message.role == AIMessageRole.system)
        .map((message) => message.content ?? '')
        .where((value) => value.isNotEmpty)
        .join('\n');
    final model = gg.GenerativeModel(
      model: request.model,
      apiKey: key,
      httpClient: TransportHttpClient(
        transport: _transport,
        cancel: cancel,
        timeout: defaultTimeout,
        providerId: id,
        baseUri: _baseUri,
        sdkBasePath: _sdkBasePath,
      ),
      generationConfig: gg.GenerationConfig(
        temperature: request.temperature,
        maxOutputTokens: request.maxOutputTokens,
      ),
      tools: request.tools.isEmpty
          ? null
          : [
              gg.Tool(
                functionDeclarations: [
                  for (final tool in request.tools)
                    gg.FunctionDeclaration(
                      tool.name,
                      tool.description,
                      _schema(tool.inputSchema),
                    ),
                ],
              ),
            ],
      systemInstruction: system.isEmpty ? null : gg.Content.system(system),
    );
    try {
      final responses = model.generateContentStream(_contents(request));
      // Gemini may report one function call over several chunks (name first,
      // arguments later), so calls are merged across chunks and emitted once,
      // complete, when the candidate finishes or the stream ends.
      final calls = <String, _PendingFunctionCall>{};
      List<AIStreamEvent> drainCalls() {
        final events = <AIStreamEvent>[
          for (final call in calls.values) AIToolCallEvent(call.toCall()),
        ];
        calls.clear();
        return events;
      }

      await for (final response in responses) {
        cancel.throwIfCancelled();
        final usage = response.usageMetadata;
        if (usage != null) {
          yield AIUsageEvent(
            TokenUsage(
              inputTokens: usage.promptTokenCount,
              outputTokens: usage.candidatesTokenCount,
              totalTokens: usage.totalTokenCount,
            ),
          );
        }
        for (final candidate in response.candidates) {
          // Two calls to the same tool in one turn stay distinct by their
          // occurrence order within the chunk, while the first occurrence keeps
          // receiving later fragments of the same call.
          final occurrences = <String, int>{};
          for (final part in candidate.content.parts) {
            switch (part) {
              case gg.TextPart(:final text) when text.isNotEmpty:
                yield AITextDeltaEvent(text);
              case gg.FunctionCall(:final name, :final args):
                final occurrence = occurrences.update(
                  name,
                  (value) => value + 1,
                  ifAbsent: () => 0,
                );
                calls
                    .putIfAbsent(
                      '$name#$occurrence',
                      () => _PendingFunctionCall(name),
                    )
                    .merge(args);
              default:
                break;
            }
          }
          final finish = candidate.finishReason;
          if (finish != null) {
            for (final event in drainCalls()) {
              yield event;
            }
            yield AICompletedEvent(finishReason: _geminiFinishReason(finish));
          }
        }
      }
      for (final event in drainCalls()) {
        yield event;
      }
    } on ProviderGatewayException {
      rethrow;
    } on CancelledException catch (e) {
      throw ProviderCancelledException(providerId: id, reason: e.reason);
    } on gg.GenerativeAISdkException catch (e) {
      throw ProviderGatewayException(
        code: ShadowErrorCode.providerStreamBroken,
        message: 'Malformed Gemini response: ${e.message}',
        retryable: false,
        providerId: id,
      );
    } on gg.GenerativeAIException catch (e) {
      throw ProviderGatewayException(
        code: ShadowErrorCode.providerStreamBroken,
        message: e.message,
        retryable: false,
        providerId: id,
      );
    } catch (e) {
      throw normalizeTransportError(e, providerId: id);
    }
  }

  /// Maps the SDK's finish-reason enum onto Gemini's wire spelling.
  ///
  /// `finishReason` carries what the provider sent (`MAX_TOKENS`), never the SDK's
  /// Dart enum name (`maxTokens`). Exhaustive on purpose so a new SDK value is
  /// mapped rather than leaked into the contract.
  static String _geminiFinishReason(gg.FinishReason reason) => switch (reason) {
    gg.FinishReason.unspecified => 'FINISH_REASON_UNSPECIFIED',
    gg.FinishReason.stop => 'STOP',
    gg.FinishReason.maxTokens => 'MAX_TOKENS',
    gg.FinishReason.safety => 'SAFETY',
    gg.FinishReason.recitation => 'RECITATION',
    gg.FinishReason.other => 'OTHER',
  };

  /// Gemini has no tool-call ids, so the normalizer derives a stable one from
  /// the function name exactly as the previous raw implementation did.
  static List<gg.Content> _contents(AIRequest request) {
    final out = <gg.Content>[];
    for (final message in request.messages) {
      switch (message.role) {
        case AIMessageRole.system:
          continue; // carried by the model's systemInstruction
        case AIMessageRole.tool:
          out.add(
            gg.Content.functionResponses([
              gg.FunctionResponse(message.name ?? 'tool', {
                'content': message.content ?? '',
                'tool_call_id': message.toolCallId,
              }),
            ]),
          );
        case AIMessageRole.assistant:
          final parts = <gg.Part>[
            if ((message.content ?? '').isNotEmpty)
              gg.TextPart(message.content!),
            for (final call in message.toolCalls)
              gg.FunctionCall(call.name, call.arguments),
          ];
          out.add(gg.Content.model(parts.isEmpty ? [gg.TextPart('')] : parts));
        case AIMessageRole.user:
          out.add(gg.Content('user', [gg.TextPart(message.content ?? '')]));
      }
    }
    return out;
  }

  /// Projects the gateway's closed JSON-schema subset onto the SDK's [gg.Schema].
  ///
  /// Keywords the SDK cannot express (for example `additionalProperties` or
  /// `oneOf`) are dropped; the gateway contract only promises the subset mapped
  /// here, and Gemini rejects the rest anyway.
  static gg.Schema? _schema(Map<String, Object?>? json) {
    if (json == null || json.isEmpty) return null;
    final properties = json['properties'];
    final items = json['items'];
    final type = _schemaType(
      json['type'],
      properties: properties,
      items: items,
    );
    return gg.Schema(
      type,
      description: json['description'] as String?,
      format: json['format'] as String?,
      nullable: json['nullable'] as bool?,
      enumValues: switch (json['enum']) {
        final List<Object?> values => [for (final value in values) '$value'],
        _ => null,
      },
      items: items is Map ? _schema(items.cast<String, Object?>()) : null,
      properties: properties is Map
          ? {
              for (final entry in properties.entries)
                '${entry.key}': _schema(
                  entry.value is Map
                      ? (entry.value as Map).cast<String, Object?>()
                      : const <String, Object?>{},
                )!,
            }
          : null,
      requiredProperties: switch (json['required']) {
        final List<Object?> values => [for (final value in values) '$value'],
        _ => null,
      },
    );
  }

  static gg.SchemaType _schemaType(
    Object? type, {
    Object? properties,
    Object? items,
  }) => switch ('${type ?? ''}'.toLowerCase()) {
    'object' => gg.SchemaType.object,
    'array' => gg.SchemaType.array,
    'number' => gg.SchemaType.number,
    'integer' => gg.SchemaType.integer,
    'boolean' => gg.SchemaType.boolean,
    'string' => gg.SchemaType.string,
    _ when properties is Map => gg.SchemaType.object,
    _ when items != null => gg.SchemaType.array,
    _ => gg.SchemaType.string,
  };
}

/// One function call whose arguments are still arriving across chunks.
class _PendingFunctionCall {
  _PendingFunctionCall(this.name);

  final String name;
  final Map<String, Object?> _arguments = <String, Object?>{};

  void merge(Map<String, Object?> args) => _arguments.addAll(args);

  AIToolCall toCall() => AIToolCall(
    // Gemini has no tool-call ids, so the id stays a stable function of the name.
    id: 'tool_call_${name.hashCode}',
    name: name,
    arguments: _arguments,
  );
}
