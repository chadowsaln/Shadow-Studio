import 'package:anthropic_sdk_dart/anthropic_sdk_dart.dart' as sdk;
import 'package:shadow_contracts/shadow_contracts.dart';

import '../credential_store.dart';
import '../http_provider_transport.dart';
import '../provider_exception.dart';
import '../provider_transport.dart';
import '../tool_call_normalizer.dart';
import '../transport_http_client.dart';
import 'adapter_utils.dart';

/// Anthropic provider backed by the community `anthropic_sdk_dart` SDK.
///
/// The SDK owns message/blocks schemas and SSE decoding; the gateway transport
/// underneath it owns credentials, timeouts, cancellation and retries.
class AnthropicAdapter implements AIProvider {
  AnthropicAdapter({
    ProviderTransport? transport,
    CredentialStore? credentialStore,
    Uri? baseUri,
    this.defaultTimeout = const Duration(seconds: 60),
  }) : _transport = transport ?? HttpClientProviderTransport(),
       _credentials = ProviderCredentialResolver(
         credentialStore ?? InMemoryCredentialStore(),
       ),
       _baseUri = baseUri ?? Uri.parse('https://api.anthropic.com/v1');

  static const provider = 'anthropic';
  final ProviderTransport _transport;
  final ProviderCredentialResolver _credentials;
  final Uri _baseUri;
  final Duration defaultTimeout;

  @override
  String get id => provider;
  @override
  String get displayName => 'Anthropic';
  @override
  Set<ProviderFeature> get features => const {
    ProviderFeature.textGeneration,
    ProviderFeature.streaming,
    ProviderFeature.toolCalling,
    ProviderFeature.vision,
    ProviderFeature.promptCaching,
  };

  static const _models = <AIModel>[
    AIModel(
      id: 'claude-3-5-sonnet-latest',
      providerId: provider,
      displayName: 'Claude 3.5 Sonnet',
      features: {
        ProviderFeature.textGeneration,
        ProviderFeature.streaming,
        ProviderFeature.toolCalling,
        ProviderFeature.vision,
        ProviderFeature.promptCaching,
      },
      contextWindowTokens: 200000,
    ),
    AIModel(
      id: 'claude-3-5-haiku-latest',
      providerId: provider,
      displayName: 'Claude 3.5 Haiku',
      features: {
        ProviderFeature.textGeneration,
        ProviderFeature.streaming,
        ProviderFeature.toolCalling,
      },
      contextWindowTokens: 200000,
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
    final client = sdk.AnthropicClient(
      apiKey: key,
      baseUrl: _baseUri.toString().replaceFirst(RegExp(r'/$'), ''),
      retries: 0,
      client: TransportHttpClient(
        transport: _transport,
        cancel: cancel,
        timeout: defaultTimeout,
        providerId: id,
        // Anthropic streams its failures as a `type: error` event and the SDK
        // decodes them into `ErrorEvent`, mapped below.
        sdkHandlesErrorEvents: true,
      ),
    );
    try {
      final system = request.messages
          .where((message) => message.role == AIMessageRole.system)
          .map((message) => message.content ?? '')
          .where((value) => value.isNotEmpty)
          .join('\n');
      final messages = <sdk.Message>[
        for (final message in request.messages)
          if (message.role != AIMessageRole.system) _message(message),
      ];
      final tools = request.tools
          .map(
            (tool) => sdk.Tool.custom(
              name: tool.name,
              description: tool.description,
              inputSchema: tool.inputSchema,
            ),
          )
          .toList(growable: false);
      final events = client.createMessageStream(
        request: sdk.CreateMessageRequest(
          model: sdk.Model.modelId(request.model),
          messages: messages,
          maxTokens: request.maxOutputTokens,
          temperature: request.temperature,
          system: system.isEmpty
              ? null
              : sdk.CreateMessageRequestSystem.text(system),
          tools: tools.isEmpty ? null : tools,
        ),
      );
      // Tool use arrives as a start block followed by `input_json_delta`
      // fragments that cut the argument JSON mid-token; one call is emitted per
      // block once its fragments end.
      final toolUses = <int, _PendingToolUse>{};
      await for (final event in events) {
        cancel.throwIfCancelled();
        switch (event) {
          case sdk.MessageStartEvent(:final message):
            final usage = message.usage;
            if (usage != null) {
              yield AIUsageEvent(
                TokenUsage(
                  inputTokens: usage.inputTokens,
                  outputTokens: usage.outputTokens,
                ),
              );
            }
          case sdk.ContentBlockStartEvent(:final contentBlock, :final index):
            if (contentBlock is sdk.ToolUseBlock) {
              toolUses[index] = _PendingToolUse(
                id: contentBlock.id,
                name: contentBlock.name,
                input: contentBlock.input,
              );
            }
          case sdk.ContentBlockDeltaEvent(:final delta, :final index):
            switch (delta) {
              case sdk.TextBlockDelta(:final text):
                if (text.isNotEmpty) yield AITextDeltaEvent(text);
              case sdk.InputJsonBlockDelta(:final partialJson):
                if (partialJson != null) {
                  toolUses[index]?.json.write(partialJson);
                }
              default:
                break;
            }
          case sdk.ContentBlockStopEvent(:final index):
            final toolUse = toolUses.remove(index);
            if (toolUse != null) {
              yield AIToolCallEvent(toolUse.toCall(providerId: id));
            }
          case sdk.MessageDeltaEvent(:final usage, :final delta):
            yield AIUsageEvent(TokenUsage(outputTokens: usage.outputTokens));
            // The provider's own stop reason, in wire spelling. Pre-SDK the
            // adapter emitted it here and again as `stop` at message_stop.
            final stopReason = delta.stopReason;
            if (stopReason != null) {
              yield AICompletedEvent(
                finishReason: _anthropicStopReason(stopReason),
              );
            }
          case sdk.MessageStopEvent():
            yield const AICompletedEvent(finishReason: 'stop');
          case sdk.ErrorEvent(:final error):
            throw ProviderGatewayException(
              code: ShadowErrorCode.providerStreamBroken,
              message: error.message,
              retryable: false,
              providerId: id,
            );
          default:
            break; // ping needs no gateway event
        }
      }
      // Streams that omit the closing block stop still deliver their call.
      for (final toolUse in toolUses.values) {
        yield AIToolCallEvent(toolUse.toCall(providerId: id));
      }
    } on sdk.AnthropicClientException catch (e) {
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
      client.endSession();
    }
  }

  /// Maps the SDK's stop-reason enum onto Anthropic's wire spelling.
  ///
  /// `finishReason` carries what the provider sent (`tool_use`), never the SDK's
  /// Dart enum name (`toolUse`). Exhaustive on purpose: a new SDK value has to be
  /// mapped rather than leak.
  static String _anthropicStopReason(sdk.StopReason reason) => switch (reason) {
    sdk.StopReason.endTurn => 'end_turn',
    sdk.StopReason.maxTokens => 'max_tokens',
    sdk.StopReason.stopSequence => 'stop_sequence',
    sdk.StopReason.toolUse => 'tool_use',
    sdk.StopReason.pauseTurn => 'pause_turn',
    sdk.StopReason.refusal => 'refusal',
  };

  /// Maps one gateway message onto an Anthropic message, keeping tool calls and
  /// tool results as content blocks exactly as the raw-HTTP implementation did.
  static sdk.Message _message(AIMessage message) {
    if (message.role == AIMessageRole.tool) {
      return sdk.Message(
        role: sdk.MessageRole.user,
        content: sdk.MessageContent.blocks([
          sdk.Block.toolResult(
            toolUseId: message.toolCallId ?? '',
            content: sdk.ToolResultBlockContent.text(message.content ?? ''),
          ),
        ]),
      );
    }
    final blocks = <sdk.Block>[
      if ((message.content ?? '').isNotEmpty)
        sdk.Block.text(text: message.content!),
      if (message.role == AIMessageRole.assistant)
        for (final call in message.toolCalls)
          sdk.Block.toolUse(
            id: call.id,
            name: call.name,
            input: call.arguments,
          ),
    ];
    return sdk.Message(
      role: message.role == AIMessageRole.assistant
          ? sdk.MessageRole.assistant
          : sdk.MessageRole.user,
      content: sdk.MessageContent.blocks(blocks),
    );
  }
}

/// One tool-use block whose argument JSON is still streaming in.
class _PendingToolUse {
  _PendingToolUse({
    required this.id,
    required this.name,
    required Map<String, dynamic> input,
  }) : _input = Map<String, Object?>.from(input);

  final String id;
  final String name;
  final Map<String, Object?> _input;
  final StringBuffer json = StringBuffer();

  AIToolCall toCall({required String providerId}) => AIToolCall(
    id: id.isEmpty ? 'tool_call_${name.hashCode}' : id,
    name: name,
    // Anthropic starts the block with an empty input object and streams the real
    // arguments as JSON fragments, so fragments win whenever any arrived.
    arguments: json.toString().trim().isEmpty
        ? _input
        : ToolCallNormalizer.parseCompleteArguments(
            json.toString(),
            toolName: name,
            providerId: providerId,
          ),
  );
}
