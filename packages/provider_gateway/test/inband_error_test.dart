// Real-socket coverage for provider errors delivered inside a `200` stream.
//
// OpenAI-compatible providers answer `200` and then report the failure in the
// body. Their SDK parsers accept that payload as an empty chunk, so without a
// guard in the SSE bridge a throttled run reads as a successful empty reply.
// These tests drive the real adapters through the real HTTP transport against a
// local server and assert the surfaced exception, not the absence of events.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:shadow_contracts/shadow_contracts.dart';
import 'package:shadow_provider_gateway/provider_gateway.dart';
import 'package:test/test.dart';

const _request = AIRequest(
  model: 'm',
  messages: <AIMessage>[AIMessage(role: AIMessageRole.user, content: 'hi')],
);

/// A provider stub that streams raw SSE payloads and counts the requests it saw.
class _ProviderStub {
  _ProviderStub._(this._server, this._frames);

  static Future<_ProviderStub> start(List<Object?> frames) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final stub = _ProviderStub._(server, frames);
    unawaited(stub._serve());
    return stub;
  }

  final HttpServer _server;
  final List<Object?> _frames;
  var requests = 0;

  Uri get baseUri => Uri.parse('http://127.0.0.1:${_server.port}/v1');

  Future<void> _serve() async {
    await for (final request in _server) {
      requests++;
      request.response.headers.contentType = ContentType(
        'text',
        'event-stream',
      );
      for (final frame in _frames) {
        request.response.write(
          'data: ${frame is String ? frame : jsonEncode(frame)}\n\n',
        );
      }
      await request.response.flush();
      await request.response.close();
    }
  }

  Future<void> close() => _server.close(force: true);
}

/// A streamed chunk in the OpenAI chat-completions shape.
Map<String, Object?> _chunk({
  String? content,
  String? finishReason,
  Map<String, Object?>? usage,
}) => <String, Object?>{
  'id': 'c1',
  'object': 'chat.completion.chunk',
  'created': 1,
  'model': 'm',
  'choices': <Object?>[
    <String, Object?>{
      'index': 0,
      'delta': <String, Object?>{'content': ?content},
      'finish_reason': ?finishReason,
    },
  ],
  'usage': ?usage,
};

Future<({List<AIStreamEvent> events, Object? failure})> _drain(
  AIProvider adapter,
) async {
  final events = <AIStreamEvent>[];
  Object? failure;
  try {
    await for (final event in adapter.stream(
      request: _request,
      cancel: CancellationToken(),
    )) {
      events.add(event);
    }
  } catch (error) {
    failure = error;
  }
  return (events: events, failure: failure);
}

void main() {
  InMemoryCredentialStore credentials() => InMemoryCredentialStore()
    ..saveApiKey(providerId: 'openai', apiKey: 'k')
    ..saveApiKey(providerId: 'openrouter', apiKey: 'k')
    ..saveApiKey(providerId: 'anthropic', apiKey: 'k')
    ..saveApiKey(providerId: 'gemini', apiKey: 'k');

  test(
    'an error frame after partial content raises the retryable rate-limit error',
    () async {
      final stub = await _ProviderStub.start(<Object?>[
        _chunk(content: 'hel'),
        <String, Object?>{
          'error': <String, Object?>{'message': 'slow down', 'code': 429},
        },
      ]);
      addTearDown(stub.close);

      final result = await _drain(
        OpenAIAdapter(
          transport: HttpClientProviderTransport(),
          credentialStore: credentials(),
          baseUri: stub.baseUri,
        ),
      );

      final failure = result.failure;
      expect(failure, isA<ProviderGatewayException>());
      final error = failure! as ProviderGatewayException;
      expect(error.code, ShadowErrorCode.providerRateLimit);
      expect(error.statusCode, 429);
      expect(error.retryable, isTrue);
      expect(error.message, 'slow down');
      expect(error.providerId, 'openai');

      // The partial reply that preceded the error is delivered; nothing claims
      // the turn completed.
      expect(
        result.events.whereType<AITextDeltaEvent>().map((e) => e.delta),
        <String>['hel'],
      );
      expect(result.events.whereType<AICompletedEvent>(), isEmpty);
      // A stream error must not be retried by the SDK behind our back.
      expect(stub.requests, 1);
    },
  );

  test('OpenRouter error frames keep OpenRouter as the provider', () async {
    final stub = await _ProviderStub.start(<Object?>[
      <String, Object?>{
        'error': <String, Object?>{'message': 'upstream failed', 'code': 429},
      },
    ]);
    addTearDown(stub.close);

    final result = await _drain(
      OpenRouterAdapter(
        transport: HttpClientProviderTransport(),
        credentialStore: credentials(),
        baseUri: stub.baseUri,
      ),
    );

    expect(
      result.failure,
      isA<ProviderGatewayException>()
          .having((e) => e.code, 'code', ShadowErrorCode.providerRateLimit)
          .having((e) => e.providerId, 'providerId', 'openrouter')
          .having((e) => e.statusCode, 'statusCode', 429)
          .having((e) => e.retryable, 'retryable', isTrue),
    );
    // A failed frame is never mistaken for a finished turn.
    expect(result.events.whereType<AICompletedEvent>(), isEmpty);
    expect(stub.requests, 1);
  });

  test('a bare status frame is mapped without an error object', () async {
    final stub = await _ProviderStub.start(<Object?>[
      <String, Object?>{'status': 503, 'message': 'backend down'},
    ]);
    addTearDown(stub.close);

    final result = await _drain(
      OpenAIAdapter(
        transport: HttpClientProviderTransport(),
        credentialStore: credentials(),
        baseUri: stub.baseUri,
      ),
    );

    expect(
      result.failure,
      isA<ProviderGatewayException>()
          .having((e) => e.statusCode, 'statusCode', 503)
          .having((e) => e.retryable, 'retryable', isTrue)
          .having((e) => e.message, 'message', 'backend down'),
    );
  });

  test('an error frame with no content is not reported as an empty stream',
      () async {
    final stub = await _ProviderStub.start(<Object?>[
      <String, Object?>{
        'error': <String, Object?>{'message': 'quota exceeded', 'code': 400},
      },
    ]);
    addTearDown(stub.close);

    final result = await _drain(
      OpenAIAdapter(
        transport: HttpClientProviderTransport(),
        credentialStore: credentials(),
        baseUri: stub.baseUri,
      ),
    );

    // The transport's own "stream ended without any event" error would be a
    // retryable stream failure; the provider's real cause wins.
    expect(
      result.failure,
      isA<ProviderGatewayException>()
          .having((e) => e.message, 'message', 'quota exceeded')
          .having((e) => e.statusCode, 'statusCode', 400)
          .having((e) => e.retryable, 'retryable', isFalse),
    );
  });

  test("Anthropic's own error event keeps its provider classification", () async {
    // `type: error` is Anthropic's envelope: its SDK decodes it into an
    // `ErrorEvent` that the adapter maps, so the bridge must not reclassify it.
    final stub = await _ProviderStub.start(<Object?>[
      <String, Object?>{
        'type': 'error',
        'error': <String, Object?>{
          'type': 'overloaded_error',
          'message': 'overloaded',
        },
      },
    ]);
    addTearDown(stub.close);

    final result = await _drain(
      AnthropicAdapter(
        transport: HttpClientProviderTransport(),
        credentialStore: credentials(),
        baseUri: stub.baseUri,
      ),
    );

    expect(
      result.failure,
      isA<ProviderGatewayException>()
          .having((e) => e.code, 'code', ShadowErrorCode.providerStreamBroken)
          .having((e) => e.retryable, 'retryable', isFalse)
          .having((e) => e.message, 'message', 'overloaded'),
    );
  });

  test('a Gemini error frame carries its status instead of a generic failure',
      () async {
    final stub = await _ProviderStub.start(<Object?>[
      <String, Object?>{
        'error': <String, Object?>{
          'code': 429,
          'message': 'gemini slow down',
          'status': 'RESOURCE_EXHAUSTED',
        },
      },
    ]);
    addTearDown(stub.close);

    final result = await _drain(
      GeminiAdapter(
        transport: HttpClientProviderTransport(),
        credentialStore: credentials(),
        baseUri: stub.baseUri,
      ),
    );

    expect(
      result.failure,
      isA<ProviderGatewayException>()
          .having((e) => e.code, 'code', ShadowErrorCode.providerRateLimit)
          .having((e) => e.statusCode, 'statusCode', 429)
          .having((e) => e.message, 'message', 'gemini slow down'),
    );
  });

  test('a healthy stream still completes normally', () async {
    final stub = await _ProviderStub.start(<Object?>[
      _chunk(content: 'hi'),
      _chunk(
        finishReason: 'stop',
        usage: <String, Object?>{
          'prompt_tokens': 3,
          'completion_tokens': 1,
          'total_tokens': 4,
        },
      ),
      '[DONE]',
    ]);
    addTearDown(stub.close);

    final result = await _drain(
      OpenAIAdapter(
        transport: HttpClientProviderTransport(),
        credentialStore: credentials(),
        baseUri: stub.baseUri,
      ),
    );

    expect(result.failure, isNull);
    expect(
      result.events.whereType<AITextDeltaEvent>().map((e) => e.delta),
      <String>['hi'],
    );
    expect(
      result.events.whereType<AICompletedEvent>().single.finishReason,
      'stop',
    );
    expect(
      result.events.whereType<AIUsageEvent>().single.usage.totalTokens,
      4,
    );
  });
}
