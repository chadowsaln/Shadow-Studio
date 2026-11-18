import 'package:openai_dart/openai_dart.dart' as sdk;
import 'package:shadow_contracts/shadow_contracts.dart';

import '../provider_exception.dart';
import '../provider_transport.dart';
import '../tool_call_normalizer.dart';
import '../transport_http_client.dart';

/// Shared plumbing for providers that speak the OpenAI chat-completions wire
/// format (OpenAI itself and OpenRouter's compatible endpoint).
///
/// One construction path, one request mapping and one stream-event mapping, so
/// both adapters differ only in credentials, base URI and catalog handling.
sdk.OpenAIClient openAiCompatibleClient({
  required String providerId,
  required String apiKey,
  required Uri baseUri,
  required ProviderTransport transport,
  required CancellationToken cancel,
  required Duration timeout,
  String? beta = 'assistants=v2',
}) => sdk.OpenAIClient(
  apiKey: apiKey,
  baseUrl: baseUri.toString().replaceFirst(RegExp(r'/$'), ''),
  beta: beta,
  retries: 0,
  client: TransportHttpClient(
    transport: transport,
    cancel: cancel,
    timeout: timeout,
    providerId: providerId,
  ),
);

/// Maps gateway messages onto the SDK's chat message types.
List<sdk.ChatCompletionMessage> openAiChatMessages(AIRequest request) => [
  for (final message in request.messages) _message(message),
];

sdk.ChatCompletionMessage _message(AIMessage message) {
  final content = message.content ?? '';
  switch (message.role) {
    case AIMessageRole.system:
      return sdk.ChatCompletionMessage.system(content: content);
    case AIMessageRole.user:
      return sdk.ChatCompletionMessage.user(
        content: sdk.ChatCompletionUserMessageContent.string(content),
      );
    case AIMessageRole.assistant:
      return sdk.ChatCompletionMessage.assistant(
        content: message.toolCalls.isEmpty
            ? content
            : (content.isEmpty ? null : content),
        toolCalls: message.toolCalls.isEmpty
            ? null
            : [
                for (final call in message.toolCalls)
                  sdk.ChatCompletionMessageToolCall(
                    id: call.id,
                    type: sdk.ChatCompletionMessageToolCallType.function,
                    function: sdk.ChatCompletionMessageFunctionCall(
                      name: call.name,
                      arguments: call.argumentsJson,
                    ),
                  ),
              ],
      );
    case AIMessageRole.tool:
      return sdk.ChatCompletionMessage.tool(
        content: content,
        toolCallId: message.toolCallId ?? '',
      );
  }
}

/// Maps gateway tool definitions onto the SDK's chat tool types, if any.
List<sdk.ChatCompletionTool>? openAiChatTools(AIRequest request) =>
    request.tools.isEmpty
    ? null
    : [
        for (final tool in request.tools)
          sdk.ChatCompletionTool(
            type: sdk.ChatCompletionToolType.function,
            function: sdk.FunctionObject(
              name: tool.name,
              description: tool.description,
              parameters: tool.inputSchema,
            ),
          ),
      ];

/// Maps the SDK's finish-reason enum onto the provider's wire spelling.
///
/// `finishReason` is part of the gateway event contract and carries the value
/// the provider sent (`tool_calls`), never the SDK's Dart enum name
/// (`toolCalls`). The switch is exhaustive so a new SDK value forces a decision
/// here instead of leaking silently.
String openAiFinishReason(sdk.ChatCompletionFinishReason reason) =>
    switch (reason) {
      sdk.ChatCompletionFinishReason.stop => 'stop',
      sdk.ChatCompletionFinishReason.length => 'length',
      sdk.ChatCompletionFinishReason.toolCalls => 'tool_calls',
      sdk.ChatCompletionFinishReason.contentFilter => 'content_filter',
      sdk.ChatCompletionFinishReason.functionCall => 'function_call',
    };

/// Translates decoded chat-completion chunks into gateway stream events.
///
/// Text and usage stream through as they arrive. Tool calls do not: the wire
/// format splits one call's `id`, `name` and `arguments` across many chunks, and
/// the argument JSON is cut mid-token, so fragments are accumulated per call
/// index and emitted once — complete and parseable — when the choice finishes or
/// the stream ends.
Stream<AIStreamEvent> openAiChatStreamEvents(
  Stream<sdk.CreateChatCompletionStreamResponse> chunks, {
  required String providerId,
}) async* {
  final pending = <int, _PendingToolCall>{};

  await for (final chunk in chunks) {
    final usage = chunk.usage;
    if (usage != null) {
      yield AIUsageEvent(
        TokenUsage(
          inputTokens: usage.promptTokens,
          outputTokens: usage.completionTokens,
          totalTokens: usage.totalTokens,
        ),
      );
    }
    for (final choice in chunk.choices ??
        const <sdk.ChatCompletionStreamResponseChoice>[]) {
      final delta = choice.delta;
      final text = delta?.content;
      if (text != null && text.isNotEmpty) yield AITextDeltaEvent(text);
      for (final call in delta?.toolCalls ??
          const <sdk.ChatCompletionStreamMessageToolCallChunk>[]) {
        // `index` identifies the call across chunks. Servers that omit it can
        // only be streaming one call at a time, so fragments land on the last
        // call being assembled.
        final key = call.index ?? (pending.isEmpty ? 0 : pending.keys.last);
        pending.putIfAbsent(key, _PendingToolCall.new).add(call);
      }
      final finish = choice.finishReason;
      if (finish != null) {
        for (final call in pending.values) {
          yield AIToolCallEvent(call.toCall(providerId: providerId));
        }
        pending.clear();
        yield AICompletedEvent(finishReason: openAiFinishReason(finish));
      }
    }
  }

  // Providers that close the stream without a finish reason still owe us calls.
  for (final call in pending.values) {
    yield AIToolCallEvent(call.toCall(providerId: providerId));
  }
}

/// One tool call being assembled from streamed fragments.
class _PendingToolCall {
  String _id = '';
  String _name = '';
  final StringBuffer _arguments = StringBuffer();

  void add(sdk.ChatCompletionStreamMessageToolCallChunk chunk) {
    final id = chunk.id;
    if (id != null && id.isNotEmpty && _id.isEmpty) _id = id;
    final function = chunk.function;
    final name = function?.name;
    // OpenAI sends the name once; some compatible gateways repeat it on every
    // fragment, so only the first non-empty name is kept.
    if (name != null && name.isNotEmpty && _name.isEmpty) _name = name;
    final fragment = function?.arguments;
    if (fragment != null && fragment.isNotEmpty) _arguments.write(fragment);
  }

  AIToolCall toCall({required String providerId}) {
    if (_name.isEmpty) {
      throw ProviderGatewayException(
        code: ShadowErrorCode.providerToolCallMalformed,
        message: 'Streamed tool call is missing a function name',
        retryable: false,
        providerId: providerId,
      );
    }
    return AIToolCall(
      id: _id.isEmpty ? 'tool_call_${_name.hashCode}' : _id,
      name: _name,
      arguments: ToolCallNormalizer.parseCompleteArguments(
        _arguments.toString(),
        toolName: _name,
        providerId: providerId,
      ),
    );
  }
}
