import 'package:shadow_contracts/shadow_contracts.dart';
import 'package:shadow_provider_gateway/provider_gateway.dart';
import 'package:test/test.dart';

void main() {
  test(
    'adapters preserve the configured base path when appending endpoints',
    () async {
      final creds = InMemoryCredentialStore();
      for (final id in <String>[
        'openai',
        'openrouter',
        'anthropic',
        'gemini',
      ]) {
        await creds.saveApiKey(providerId: id, apiKey: 'k');
      }
      final transport = MockProviderTransport(
        handler:
            ({
              required uri,
              required headers,
              required body,
              required stream,
              required timeout,
              required cancel,
            }) => Stream<Object?>.empty(),
      );
      final base = Uri.parse('http://127.0.0.1:9/v1');
      const request = AIRequest(
        model: 'm',
        messages: <AIMessage>[
          AIMessage(role: AIMessageRole.user, content: 'hi'),
        ],
      );

      await OpenAIAdapter(
        transport: transport,
        credentialStore: creds,
        baseUri: base,
      ).stream(request: request, cancel: CancellationToken()).drain<void>();
      await OpenRouterAdapter(
        transport: transport,
        credentialStore: creds,
        baseUri: base,
      ).stream(request: request, cancel: CancellationToken()).drain<void>();
      await AnthropicAdapter(
        transport: transport,
        credentialStore: creds,
        baseUri: base,
      ).stream(request: request, cancel: CancellationToken()).drain<void>();
      await GeminiAdapter(
        transport: transport,
        credentialStore: creds,
        baseUri: base,
      ).stream(request: request, cancel: CancellationToken()).drain<void>();

      expect(transport.requests.map((request) => request.uri.path), <String>[
        '/v1/chat/completions',
        '/v1/chat/completions',
        '/v1/messages',
        '/v1/models/m:streamGenerateContent',
      ]);
      expect(transport.requests.last.uri.queryParameters['alt'], 'sse');
    },
  );

  test('OpenRouter loads its live model catalog with the saved key', () async {
    final creds = InMemoryCredentialStore();
    await creds.saveApiKey(providerId: 'openrouter', apiKey: 'test-key');
    final transport = MockProviderTransport(
      handler:
          ({
            required uri,
            required headers,
            required body,
            required stream,
            required timeout,
            required cancel,
          }) {
            expect(uri.path, '/api/v1/models');
            expect(headers['Authorization'], 'Bearer test-key');
            return Stream<Object?>.value(<String, Object?>{
              'data': <Object?>[
                <String, Object?>{
                  'id': 'google/gemini-2.5-pro',
                  'name': 'Gemini 2.5 Pro',
                  'context_length': 1000000,
                },
                <String, Object?>{'id': 'openai/gpt-4.1', 'name': 'GPT-4.1'},
              ],
            });
          },
    );
    final models = await OpenRouterAdapter(
      transport: transport,
      credentialStore: creds,
      baseUri: Uri.parse('https://openrouter.ai/api/v1'),
    ).getModels(cancel: CancellationToken());
    expect(models.map((m) => m.id), [
      'google/gemini-2.5-pro',
      'openai/gpt-4.1',
    ]);
  });

  test('OpenRouter accepts a bare host as base URL and adds api/v1', () async {
    final creds = InMemoryCredentialStore();
    await creds.saveApiKey(providerId: 'openrouter', apiKey: 'test-key');
    final transport = MockProviderTransport(
      handler:
          ({
            required uri,
            required headers,
            required body,
            required stream,
            required timeout,
            required cancel,
          }) {
            expect(uri.path, '/api/v1/models');
            return Stream<Object?>.value(<String, Object?>{
              'data': <Object?>[
                <String, Object?>{'id': 'openai/gpt-4.1', 'name': 'GPT-4.1'},
                <String, Object?>{
                  'id': 'google/gemini-2.5-pro',
                  'name': 'Gemini 2.5 Pro',
                },
                <String, Object?>{
                  'id': 'anthropic/claude-sonnet-4',
                  'name': 'Claude Sonnet 4',
                },
              ],
            });
          },
    );
    final models = await OpenRouterAdapter(
      transport: transport,
      credentialStore: creds,
      baseUri: Uri.parse('https://openrouter.ai'),
    ).getModels(cancel: CancellationToken());
    expect(models, hasLength(3));
  });
}
