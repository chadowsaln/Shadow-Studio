import 'package:shadow_contracts/shadow_contracts.dart';
import 'package:shadow_provider_gateway/provider_gateway.dart';
import 'package:test/test.dart';

/// One fake transport handler that replays provider-native payloads.
MockProviderTransport _transport(
  Stream<Object?> Function(Uri uri) handler, {
  Object? Function(Uri uri, Object? body)? capture,
}) {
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
          capture?.call(uri, body);
          return handler(uri);
        },
  );
  return transport;
}

Future<InMemoryCredentialStore> _creds(String providerId) async {
  final creds = InMemoryCredentialStore();
  await creds.saveApiKey(providerId: providerId, apiKey: 'test-key');
  return creds;
}

const _request = AIRequest(
  model: 'gateway-model',
  messages: <AIMessage>[
    AIMessage(role: AIMessageRole.system, content: 'be brief'),
    AIMessage(role: AIMessageRole.user, content: 'hello'),
  ],
  tools: <AIToolDefinition>[
    AIToolDefinition(
      name: 'timeline_edit',
      description: 'edit the timeline',
      inputSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'start': <String, Object?>{'type': 'integer'},
        },
        'required': <Object?>['start'],
      },
    ),
  ],
);

void main() {
  group('OpenAI runs through openai_dart', () {
    test('streams text, usage and completion from SDK chunks', () async {
      final transport = _transport(
        (_) => Stream<Object?>.fromIterable(<Object?>[
          <String, Object?>{
            'id': 'c1',
            'object': 'chat.completion.chunk',
            'model': 'gateway-model',
            'choices': <Object?>[
              <String, Object?>{
                'index': 0,
                'delta': <String, Object?>{'content': 'hel'},
              },
            ],
          },
          <String, Object?>{
            'id': 'c1',
            'object': 'chat.completion.chunk',
            'model': 'gateway-model',
            'choices': <Object?>[
              <String, Object?>{
                'index': 0,
                'delta': <String, Object?>{'content': 'lo'},
                'finish_reason': 'stop',
              },
            ],
            'usage': <String, Object?>{
              'prompt_tokens': 3,
              'completion_tokens': 2,
              'total_tokens': 5,
            },
          },
        ]),
      );
      final events = await OpenAIAdapter(
        transport: transport,
        credentialStore: await _creds('openai'),
      ).stream(request: _request, cancel: CancellationToken()).toList();

      expect(
        events.whereType<AITextDeltaEvent>().map((e) => e.delta).join(),
        'hello',
      );
      expect(events.whereType<AIUsageEvent>().last.usage.totalTokens, 5);
      expect(
        events.whereType<AICompletedEvent>().single.finishReason,
        'stop',
      );

      final sent = transport.requests.single;
      expect(sent.method, 'POST');
      expect(sent.uri.path, '/v1/chat/completions');
      expect(sent.headers['authorization'], 'Bearer test-key');
      final body = sent.body! as Map<String, Object?>;
      expect(body['model'], 'gateway-model');
      expect(body['stream'], isTrue);
      expect(body['max_tokens'], 2048);
      final messages = body['messages']! as List<Object?>;
      expect(
        messages.map((m) => (m as Map<String, Object?>)['role']),
        <String>['system', 'user'],
      );
      final tools = body['tools']! as List<Object?>;
      expect(
        ((tools.single as Map<String, Object?>)['function']
            as Map<String, Object?>)['name'],
        'timeline_edit',
      );
    });

    test('keeps tool history wire-compatible', () async {
      final transport = _transport(
        (_) => Stream<Object?>.value(<String, Object?>{
          'choices': <Object?>[
            <String, Object?>{
              'index': 0,
              'delta': <String, Object?>{},
              'finish_reason': 'stop',
            },
          ],
        }),
      );
      await OpenAIAdapter(
        transport: transport,
        credentialStore: await _creds('openai'),
      )
          .stream(
            request: const AIRequest(
              model: 'gpt-4o-mini',
              messages: <AIMessage>[
                AIMessage(role: AIMessageRole.user, content: 'trim it'),
                AIMessage(
                  role: AIMessageRole.assistant,
                  toolCalls: <AIToolCall>[
                    AIToolCall(
                      id: 'call-1',
                      name: 'timeline_edit',
                      arguments: <String, Object?>{'start': 4},
                    ),
                  ],
                ),
                AIMessage(
                  role: AIMessageRole.tool,
                  toolCallId: 'call-1',
                  content: 'ok',
                ),
              ],
            ),
            cancel: CancellationToken(),
          )
          .drain<void>();

      final messages =
          (transport.requests.single.body! as Map<String, Object?>)['messages']!
              as List<Object?>;
      final assistant = messages[1] as Map<String, Object?>;
      expect(assistant['role'], 'assistant');
      expect(
        ((assistant['tool_calls']! as List<Object?>).single
            as Map<String, Object?>)['id'],
        'call-1',
      );
      final tool = messages[2] as Map<String, Object?>;
      expect(tool['role'], 'tool');
      expect(tool['tool_call_id'], 'call-1');
      expect(tool['content'], 'ok');
    });

    test('assembles argument fragments split mid-token into one call', () async {
      final transport = _transport(
        (_) => Stream<Object?>.fromIterable(<Object?>[
          <String, Object?>{
            'choices': <Object?>[
              <String, Object?>{
                'index': 0,
                'delta': <String, Object?>{
                  'tool_calls': <Object?>[
                    <String, Object?>{
                      'index': 0,
                      'id': 'call_1',
                      'type': 'function',
                      'function': <String, Object?>{
                        'name': 'timeline_edit',
                        'arguments': '',
                      },
                    },
                  ],
                },
              },
            ],
          },
          <String, Object?>{
            'choices': <Object?>[
              <String, Object?>{
                'index': 0,
                'delta': <String, Object?>{
                  'tool_calls': <Object?>[
                    <String, Object?>{
                      'index': 0,
                      'function': <String, Object?>{'arguments': '{"sta'},
                    },
                  ],
                },
              },
            ],
          },
          <String, Object?>{
            'choices': <Object?>[
              <String, Object?>{
                'index': 0,
                'delta': <String, Object?>{
                  'tool_calls': <Object?>[
                    <String, Object?>{
                      'index': 0,
                      'function': <String, Object?>{'arguments': 'rt": 4}'},
                    },
                  ],
                },
                'finish_reason': 'tool_calls',
              },
            ],
          },
        ]),
      );
      final events = await OpenAIAdapter(
        transport: transport,
        credentialStore: await _creds('openai'),
      ).stream(request: _request, cancel: CancellationToken()).toList();

      final call = events.whereType<AIToolCallEvent>().single.call;
      expect(call.id, 'call_1');
      expect(call.name, 'timeline_edit');
      expect(call.arguments, <String, Object?>{'start': 4});
      // The wire value, not the SDK's `toolCalls`.
      expect(events.last, isA<AICompletedEvent>());
      expect(
        events.whereType<AICompletedEvent>().single.finishReason,
        'tool_calls',
      );
    });
    test('keeps parallel tool calls separate and ordered', () async {
      final transport = _transport(
        (_) => Stream<Object?>.fromIterable(<Object?>[
          <String, Object?>{
            'choices': <Object?>[
              <String, Object?>{
                'index': 0,
                'delta': <String, Object?>{
                  'tool_calls': <Object?>[
                    <String, Object?>{
                      'index': 0,
                      'id': 'call_a',
                      'type': 'function',
                      'function': <String, Object?>{
                        'name': 'timeline_edit',
                        'arguments': '{"sta',
                      },
                    },
                    <String, Object?>{
                      'index': 1,
                      'id': 'call_b',
                      'type': 'function',
                      'function': <String, Object?>{
                        'name': 'media_probe',
                        'arguments': '{"ass',
                      },
                    },
                  ],
                },
              },
            ],
          },
          <String, Object?>{
            'choices': <Object?>[
              <String, Object?>{
                'index': 0,
                'delta': <String, Object?>{
                  'tool_calls': <Object?>[
                    <String, Object?>{
                      'index': 0,
                      'function': <String, Object?>{'arguments': 'rt": 1}'},
                    },
                    <String, Object?>{
                      'index': 1,
                      'function': <String, Object?>{'arguments': 'et": "a.mov"}'},
                    },
                  ],
                },
                'finish_reason': 'tool_calls',
              },
            ],
          },
        ]),
      );
      final calls = (await OpenAIAdapter(
        transport: transport,
        credentialStore: await _creds('openai'),
      ).stream(request: _request, cancel: CancellationToken()).toList())
          .whereType<AIToolCallEvent>()
          .map((event) => event.call)
          .toList();

      expect(calls.map((call) => call.id), <String>['call_a', 'call_b']);
      expect(calls.first.arguments, <String, Object?>{'start': 1});
      expect(calls.last.arguments, <String, Object?>{'asset': 'a.mov'});
    });

    test('emits a complete call when the stream ends without a finish reason',
        () async {
      final transport = _transport(
        (_) => Stream<Object?>.value(<String, Object?>{
          'choices': <Object?>[
            <String, Object?>{
              'index': 0,
              'delta': <String, Object?>{
                'tool_calls': <Object?>[
                  <String, Object?>{
                    'index': 0,
                    'id': 'call_end',
                    'type': 'function',
                    'function': <String, Object?>{
                      'name': 'timeline_edit',
                      'arguments': '',
                    },
                  },
                ],
              },
            },
          ],
        }),
      );
      final call = (await OpenAIAdapter(
        transport: transport,
        credentialStore: await _creds('openai'),
      ).stream(request: _request, cancel: CancellationToken()).toList())
          .whereType<AIToolCallEvent>()
          .single
          .call;

      expect(call.id, 'call_end');
      expect(call.arguments, isEmpty); // parameterless tool
    });

    test('fails loudly when assembled arguments are not a JSON object',
        () async {
      for (final arguments in <String>['{"start": ', '[1, 2]']) {
        final transport = _transport(
          (_) => Stream<Object?>.value(<String, Object?>{
            'choices': <Object?>[
              <String, Object?>{
                'index': 0,
                'delta': <String, Object?>{
                  'tool_calls': <Object?>[
                    <String, Object?>{
                      'index': 0,
                      'id': 'call_x',
                      'type': 'function',
                      'function': <String, Object?>{
                        'name': 'timeline_edit',
                        'arguments': arguments,
                      },
                    },
                  ],
                },
                'finish_reason': 'tool_calls',
              },
            ],
          }),
        );
        await expectLater(
          OpenAIAdapter(
            transport: transport,
            credentialStore: await _creds('openai'),
          ).stream(request: _request, cancel: CancellationToken()).drain<void>(),
          throwsA(
            isA<ProviderGatewayException>()
                .having(
                  (e) => e.code,
                  'code',
                  ShadowErrorCode.providerToolCallMalformed,
                )
                .having((e) => e.retryable, 'retryable', isFalse),
          ),
          reason: 'arguments: $arguments',
        );
      }
    });

    test('serves its curated catalog without a catalog request', () async {
      final transport = _transport((_) => Stream<Object?>.empty());
      final models = await OpenAIAdapter(
        transport: transport,
        credentialStore: await _creds('openai'),
      ).getModels(cancel: CancellationToken());

      expect(models.map((m) => m.id), <String>['gpt-4o', 'gpt-4o-mini']);
      expect(transport.requests, isEmpty);
    });
  });

  group('Anthropic runs through anthropic_sdk_dart', () {
    test('streams content blocks and usage from SDK events', () async {
      final transport = _transport(
        (_) => Stream<Object?>.fromIterable(<Object?>[
          <String, Object?>{
            'type': 'message_start',
            'message': <String, Object?>{
              'id': 'msg_1',
              'type': 'message',
              'role': 'assistant',
              'model': 'gateway-model',
              'content': <Object?>[],
              'stop_reason': null,
              'usage': <String, Object?>{'input_tokens': 7, 'output_tokens': 1},
            },
          },
          <String, Object?>{
            'type': 'content_block_start',
            'index': 0,
            'content_block': <String, Object?>{'type': 'text', 'text': ''},
          },
          <String, Object?>{
            'type': 'content_block_delta',
            'index': 0,
            'delta': <String, Object?>{'type': 'text_delta', 'text': 'hello'},
          },
          <String, Object?>{'type': 'content_block_stop', 'index': 0},
          <String, Object?>{
            'type': 'message_delta',
            'delta': <String, Object?>{'stop_reason': 'end_turn'},
            'usage': <String, Object?>{'output_tokens': 4},
          },
          <String, Object?>{'type': 'message_stop'},
        ]),
      );
      final events = await AnthropicAdapter(
        transport: transport,
        credentialStore: await _creds('anthropic'),
      ).stream(request: _request, cancel: CancellationToken()).toList();

      expect(
        events.whereType<AITextDeltaEvent>().single.delta,
        'hello',
      );
      expect(
        events.whereType<AIUsageEvent>().map((e) => e.usage.inputTokens),
        contains(7),
      );
      // Provider stop reason in wire spelling first, then the stream terminator.
      expect(
        events.whereType<AICompletedEvent>().map((event) => event.finishReason),
        <String>['end_turn', 'stop'],
      );

      final sent = transport.requests.single;
      expect(sent.uri.path, '/v1/messages');
      expect(sent.headers['x-api-key'], 'test-key');
      expect(sent.headers['anthropic-version'], isNotNull);
      final body = sent.body! as Map<String, Object?>;
      expect(body['stream'], isTrue);
      expect(body['model'], 'gateway-model');
      expect(body['system'], 'be brief');
      expect(body['max_tokens'], 2048);
      expect((body['messages']! as List<Object?>), hasLength(1));
      final tools = body['tools']! as List<Object?>;
      expect((tools.single as Map<String, Object?>)['name'], 'timeline_edit');
    });

    test('assembles input_json_delta fragments before emitting the call',
        () async {
      final transport = _transport(
        (_) => Stream<Object?>.fromIterable(<Object?>[
          <String, Object?>{
            'type': 'message_start',
            'message': <String, Object?>{
              'id': 'msg_1',
              'type': 'message',
              'role': 'assistant',
              'model': 'gateway-model',
              'content': <Object?>[],
              'stop_reason': null,
              'usage': <String, Object?>{'input_tokens': 3, 'output_tokens': 1},
            },
          },
          <String, Object?>{
            'type': 'content_block_start',
            'index': 0,
            'content_block': <String, Object?>{
              'type': 'tool_use',
              'id': 'toolu_1',
              'name': 'timeline_edit',
              'input': <String, Object?>{},
            },
          },
          <String, Object?>{
            'type': 'content_block_delta',
            'index': 0,
            'delta': <String, Object?>{
              'type': 'input_json_delta',
              'partial_json': '{"sta',
            },
          },
          <String, Object?>{
            'type': 'content_block_delta',
            'index': 0,
            'delta': <String, Object?>{
              'type': 'input_json_delta',
              'partial_json': 'rt": 4}',
            },
          },
          <String, Object?>{'type': 'content_block_stop', 'index': 0},
          <String, Object?>{'type': 'message_stop'},
        ]),
      );
      final events = await AnthropicAdapter(
        transport: transport,
        credentialStore: await _creds('anthropic'),
      ).stream(request: _request, cancel: CancellationToken()).toList();

      final call = events.whereType<AIToolCallEvent>().single.call;
      expect(call.id, 'toolu_1');
      expect(call.name, 'timeline_edit');
      expect(call.arguments, <String, Object?>{'start': 4});
    });

    test('still emits the call when the block stop event is missing', () async {
      final transport = _transport(
        (_) => Stream<Object?>.fromIterable(<Object?>[
          <String, Object?>{
            'type': 'content_block_start',
            'index': 0,
            'content_block': <String, Object?>{
              'type': 'tool_use',
              'id': 'toolu_2',
              'name': 'timeline_edit',
              'input': <String, Object?>{},
            },
          },
          <String, Object?>{
            'type': 'content_block_delta',
            'index': 0,
            'delta': <String, Object?>{
              'type': 'input_json_delta',
              'partial_json': '{"start": 8}',
            },
          },
        ]),
      );
      final call = (await AnthropicAdapter(
        transport: transport,
        credentialStore: await _creds('anthropic'),
      ).stream(request: _request, cancel: CancellationToken()).toList())
          .whereType<AIToolCallEvent>()
          .single
          .call;

      expect(call.arguments, <String, Object?>{'start': 8});
    });

    test('maps auth failures back onto the gateway error code', () async {
      final transport = MockProviderTransport(
        handler:
            ({
              required uri,
              required headers,
              required body,
              required stream,
              required timeout,
              required cancel,
            }) => Stream<Object?>.error(
              const ProviderGatewayException(
                code: ShadowErrorCode.providerAuth,
                message: 'bad key',
                retryable: false,
                statusCode: 401,
              ),
            ),
      );
      await expectLater(
        AnthropicAdapter(
          transport: transport,
          credentialStore: await _creds('anthropic'),
        ).stream(request: _request, cancel: CancellationToken()).drain<void>(),
        throwsA(
          isA<ProviderGatewayException>().having(
            (e) => e.code,
            'code',
            ShadowErrorCode.providerAuth,
          ),
        ),
      );
    });
  });

  group('Gemini runs through google_generative_ai', () {
    test('translates content, tools and stream chunks via the SDK', () async {
      final transport = _transport(
        (_) => Stream<Object?>.fromIterable(<Object?>[
          <String, Object?>{
            'candidates': <Object?>[
              <String, Object?>{
                'content': <String, Object?>{
                  'parts': <Object?>[
                    <String, Object?>{'text': 'hel'},
                  ],
                  'role': 'model',
                },
                'index': 0,
              },
            ],
          },
          <String, Object?>{
            'candidates': <Object?>[
              <String, Object?>{
                'content': <String, Object?>{
                  'parts': <Object?>[
                    <String, Object?>{'text': 'lo'},
                    <String, Object?>{
                      'functionCall': <String, Object?>{
                        'name': 'timeline_edit',
                        'args': <String, Object?>{'start': 4},
                      },
                    },
                  ],
                  'role': 'model',
                },
                'finishReason': 'STOP',
                'index': 0,
              },
            ],
            'usageMetadata': <String, Object?>{
              'promptTokenCount': 6,
              'candidatesTokenCount': 2,
              'totalTokenCount': 8,
            },
          },
        ]),
      );
      final events = await GeminiAdapter(
        transport: transport,
        credentialStore: await _creds('gemini'),
      ).stream(request: _request, cancel: CancellationToken()).toList();

      expect(
        events.whereType<AITextDeltaEvent>().map((e) => e.delta).join(),
        'hello',
      );
      final call = events.whereType<AIToolCallEvent>().single.call;
      expect(call.name, 'timeline_edit');
      expect(call.arguments['start'], 4);
      expect(events.whereType<AIUsageEvent>().last.usage.totalTokens, 8);
      expect(events.whereType<AICompletedEvent>().single.finishReason, 'STOP');

      final sent = transport.requests.single;
      expect(sent.uri.path, '/v1beta/models/gateway-model:streamGenerateContent');
      expect(sent.uri.queryParameters['alt'], 'sse');
      expect(sent.headers['x-goog-api-key'], 'test-key');
      final body = sent.body! as Map<String, Object?>;
      expect((body['contents']! as List<Object?>), hasLength(1));
      final content = (body['contents']! as List<Object?>).single
          as Map<String, Object?>;
      expect(content['role'], 'user');
      expect(
        ((content['parts']! as List<Object?>).single
            as Map<String, Object?>)['text'],
        'hello',
      );
      expect(
        ((body['systemInstruction']! as Map<String, Object?>)['parts']!
            as List<Object?>)
            .single,
        <String, Object?>{'text': 'be brief'},
      );
      final declaration = ((((body['tools']! as List<Object?>).single
                  as Map<String, Object?>)['functionDeclarations']!
              as List<Object?>)
          .single as Map<String, Object?>);
      expect(declaration['name'], 'timeline_edit');
      expect(
        (declaration['parameters']! as Map<String, Object?>)['type'],
        'OBJECT',
      );
      expect(
        ((declaration['parameters']! as Map<String, Object?>)['properties']!
            as Map<String, Object?>)['start'],
        isA<Map<String, Object?>>().having((p) => p['type'], 'type', 'INTEGER'),
      );
      expect(
        (declaration['parameters']! as Map<String, Object?>)['required'],
        <String>['start'],
      );
    });

    test('surfaces transport failures with their original gateway code', () async {
      final transport = MockProviderTransport(
        handler:
            ({
              required uri,
              required headers,
              required body,
              required stream,
              required timeout,
              required cancel,
            }) => Stream<Object?>.error(
              const ProviderGatewayException(
                code: ShadowErrorCode.providerAuth,
                message: 'bad key',
                retryable: false,
                statusCode: 401,
              ),
            ),
      );
      await expectLater(
        GeminiAdapter(
          transport: transport,
          credentialStore: await _creds('gemini'),
        ).stream(request: _request, cancel: CancellationToken()).drain<void>(),
        throwsA(
          isA<ProviderGatewayException>().having(
            (e) => e.statusCode,
            'statusCode',
            401,
          ),
        ),
      );
    });

    test('emits merged calls when the stream ends without a finish reason',
        () async {
      final transport = _transport(
        (_) => Stream<Object?>.value(<String, Object?>{
          'candidates': <Object?>[
            <String, Object?>{
              'content': <String, Object?>{
                'role': 'model',
                'parts': <Object?>[
                  <String, Object?>{
                    'functionCall': <String, Object?>{
                      'name': 'timeline_edit',
                      'args': <String, Object?>{'start': 2},
                    },
                  },
                ],
              },
              'index': 0,
            },
          ],
        }),
      );
      final call = (await GeminiAdapter(
        transport: transport,
        credentialStore: await _creds('gemini'),
      ).stream(request: _request, cancel: CancellationToken()).toList())
          .whereType<AIToolCallEvent>()
          .single
          .call;

      expect(call.arguments, <String, Object?>{'start': 2});
    });

    test('merges function-call parts that arrive across chunks', () async {
      final transport = _transport(
        (_) => Stream<Object?>.fromIterable(<Object?>[
          <String, Object?>{
            'candidates': <Object?>[
              <String, Object?>{
                'content': <String, Object?>{
                  'role': 'model',
                  'parts': <Object?>[
                    <String, Object?>{
                      'functionCall': <String, Object?>{
                        'name': 'timeline_edit',
                        'args': <String, Object?>{
                          'start': 4,
                        },
                      },
                    },
                  ],
                },
                'index': 0,
              },
            ],
          },
          <String, Object?>{
            'candidates': <Object?>[
              <String, Object?>{
                'content': <String, Object?>{
                  'role': 'model',
                  'parts': <Object?>[
                    <String, Object?>{
                      'functionCall': <String, Object?>{
                        'name': 'timeline_edit',
                        'args': <String, Object?>{'duration': 2},
                      },
                    },
                  ],
                },
                'finishReason': 'STOP',
                'index': 0,
              },
            ],
          },
        ]),
      );
      final events = await GeminiAdapter(
        transport: transport,
        credentialStore: await _creds('gemini'),
      ).stream(request: _request, cancel: CancellationToken()).toList();

      final call = events.whereType<AIToolCallEvent>().single.call;
      expect(call.name, 'timeline_edit');
      expect(call.arguments, <String, Object?>{'start': 4, 'duration': 2});
    });

    test('keeps two calls to the same tool in one turn distinct', () async {
      final transport = _transport(
        (_) => Stream<Object?>.value(<String, Object?>{
          'candidates': <Object?>[
            <String, Object?>{
              'content': <String, Object?>{
                'role': 'model',
                'parts': <Object?>[
                  <String, Object?>{
                    'functionCall': <String, Object?>{
                      'name': 'timeline_edit',
                      'args': <String, Object?>{'start': 1},
                    },
                  },
                  <String, Object?>{
                    'functionCall': <String, Object?>{
                      'name': 'timeline_edit',
                      'args': <String, Object?>{'start': 9},
                    },
                  },
                ],
              },
              'finishReason': 'STOP',
              'index': 0,
            },
          ],
        }),
      );
      final calls = (await GeminiAdapter(
        transport: transport,
        credentialStore: await _creds('gemini'),
      ).stream(request: _request, cancel: CancellationToken()).toList())
          .whereType<AIToolCallEvent>()
          .map((event) => event.call)
          .toList();

      expect(
        calls.map((call) => call.arguments['start']),
        <Object?>[1, 9],
      );
    });

    test('projects nested tool parameter structure intact', () async {
      const nested = AIRequest(
        model: 'gateway-model',
        messages: <AIMessage>[
          AIMessage(role: AIMessageRole.user, content: 'hello'),
        ],
        tools: <AIToolDefinition>[
          AIToolDefinition(
            name: 'timeline_edit',
            description: 'edit the timeline',
            inputSchema: <String, Object?>{
              'type': 'object',
              'properties': <String, Object?>{
                'tracks': <String, Object?>{
                  'type': 'array',
                  'description': 'tracks to update',
                  'items': <String, Object?>{
                    'type': 'object',
                    'properties': <String, Object?>{
                      'id': <String, Object?>{'type': 'string'},
                      'gain': <String, Object?>{
                        'type': 'number',
                        'nullable': true,
                      },
                      'mode': <String, Object?>{
                        'type': 'string',
                        'enum': <Object?>['replace', 'add'],
                      },
                    },
                    'required': <Object?>['id'],
                  },
                },
                'start': <String, Object?>{
                  'type': 'integer',
                  'format': 'int64',
                },
              },
              'required': <Object?>['tracks'],
            },
          ),
        ],
      );
      final transport = _transport(
        (_) => Stream<Object?>.value(<String, Object?>{
          'candidates': <Object?>[],
        }),
      );
      await GeminiAdapter(
        transport: transport,
        credentialStore: await _creds('gemini'),
      ).stream(request: nested, cancel: CancellationToken()).drain<void>();

      final body = transport.requests.single.body! as Map<String, Object?>;
      final declaration = ((((body['tools']! as List<Object?>).single
                  as Map<String, Object?>)['functionDeclarations']!
              as List<Object?>)
          .single as Map<String, Object?>);
      expect(declaration['parameters'], <String, Object?>{
        'type': 'OBJECT',
        'properties': <String, Object?>{
          'tracks': <String, Object?>{
            'type': 'ARRAY',
            'description': 'tracks to update',
            'items': <String, Object?>{
              'type': 'OBJECT',
              'properties': <String, Object?>{
                'id': <String, Object?>{'type': 'STRING'},
                'gain': <String, Object?>{'type': 'NUMBER', 'nullable': true},
                'mode': <String, Object?>{
                  'type': 'STRING',
                  'enum': <String>['replace', 'add'],
                },
              },
              'required': <String>['id'],
            },
          },
          'start': <String, Object?>{'type': 'INTEGER', 'format': 'int64'},
        },
        'required': <String>['tracks'],
      });
    });

    test('honors a configured base URI over the SDK default host', () async {
      final transport = _transport(
        (_) => Stream<Object?>.value(<String, Object?>{
          'candidates': <Object?>[],
        }),
      );
      await GeminiAdapter(
        transport: transport,
        credentialStore: await _creds('gemini'),
        baseUri: Uri.parse('http://127.0.0.1:9/proxy/v1'),
      ).stream(request: _request, cancel: CancellationToken()).drain<void>();

      final sent = transport.requests.single;
      expect(sent.uri.host, '127.0.0.1');
      expect(sent.uri.port, 9);
      expect(
        sent.uri.path,
        '/proxy/v1/models/gateway-model:streamGenerateContent',
      );
    });
  });

  group('Gateway routing', () {
    test('delivers one complete call from fragmented provider chunks', () async {
      final transport = _transport(
        (_) => Stream<Object?>.fromIterable(<Object?>[
          <String, Object?>{
            'choices': <Object?>[
              <String, Object?>{
                'index': 0,
                'delta': <String, Object?>{
                  'tool_calls': <Object?>[
                    <String, Object?>{
                      'index': 0,
                      'id': 'call_router',
                      'type': 'function',
                      'function': <String, Object?>{
                        'name': 'timeline_edit',
                        'arguments': '{"sta',
                      },
                    },
                  ],
                },
              },
            ],
          },
          <String, Object?>{
            'choices': <Object?>[
              <String, Object?>{
                'index': 0,
                'delta': <String, Object?>{
                  'tool_calls': <Object?>[
                    <String, Object?>{
                      'index': 0,
                      'function': <String, Object?>{'arguments': 'rt": 7}'},
                    },
                  ],
                },
                'finish_reason': 'tool_calls',
              },
            ],
            'usage': <String, Object?>{
              'prompt_tokens': 2,
              'completion_tokens': 3,
              'total_tokens': 5,
            },
          },
        ]),
      );
      final creds = await _creds('openai');
      final router = ProviderRouter(
        providers: <AIProvider>[
          OpenAIAdapter(transport: transport, credentialStore: creds),
        ],
        credentialStore: creds,
      );
      final events = await router
          .stream(
            request: _request,
            providerId: 'openai',
            cancel: CancellationToken(),
          )
          .toList();

      final call = events.whereType<AIToolCallEvent>().single.call;
      expect(call.arguments, <String, Object?>{'start': 7});
      // Wire spelling, never the SDK enum name `toolCalls`.
      expect(
        events.whereType<AICompletedEvent>().single.finishReason,
        'tool_calls',
      );
    });
  });

  group('finish reasons stay in provider wire spelling', () {
    Map<String, Object?> openAiChunk(String finish) => <String, Object?>{
      'choices': <Object?>[
        <String, Object?>{
          'index': 0,
          'delta': <String, Object?>{},
          'finish_reason': finish,
        },
      ],
    };

    Future<List<AIStreamEvent>> drain(Stream<AIStreamEvent> events) =>
        events.toList();

    test('OpenAI reports content_filter, not contentFilter', () async {
      final transport = _transport(
        (_) => Stream<Object?>.value(openAiChunk('content_filter')),
      );
      final events = await drain(
        OpenAIAdapter(
          transport: transport,
          credentialStore: await _creds('openai'),
        ).stream(request: _request, cancel: CancellationToken()),
      );

      expect(
        events.whereType<AICompletedEvent>().single.finishReason,
        'content_filter',
      );
    });

    test('OpenRouter reports tool_calls, not toolCalls', () async {
      final transport = _transport(
        (_) => Stream<Object?>.value(openAiChunk('tool_calls')),
      );
      final events = await drain(
        OpenRouterAdapter(
          transport: transport,
          credentialStore: await _creds('openrouter'),
        ).stream(request: _request, cancel: CancellationToken()),
      );

      expect(
        events.whereType<AICompletedEvent>().single.finishReason,
        'tool_calls',
      );
    });

    test('Anthropic reports tool_use, not toolUse', () async {
      final transport = _transport(
        (_) => Stream<Object?>.value(<String, Object?>{
          'type': 'message_delta',
          'delta': <String, Object?>{'stop_reason': 'tool_use'},
          'usage': <String, Object?>{'output_tokens': 2},
        }),
      );
      final events = await drain(
        AnthropicAdapter(
          transport: transport,
          credentialStore: await _creds('anthropic'),
        ).stream(request: _request, cancel: CancellationToken()),
      );

      expect(
        events.whereType<AICompletedEvent>().first.finishReason,
        'tool_use',
      );
    });

    test('Gemini reports MAX_TOKENS, not maxTokens', () async {
      final transport = _transport(
        (_) => Stream<Object?>.value(<String, Object?>{
          'candidates': <Object?>[
            <String, Object?>{
              'content': <String, Object?>{'role': 'model', 'parts': <Object?>[]},
              'finishReason': 'MAX_TOKENS',
              'index': 0,
            },
          ],
        }),
      );
      final events = await drain(
        GeminiAdapter(
          transport: transport,
          credentialStore: await _creds('gemini'),
        ).stream(request: _request, cancel: CancellationToken()),
      );

      expect(
        events.whereType<AICompletedEvent>().single.finishReason,
        'MAX_TOKENS',
      );
    });
  });

  group('OpenRouter runs generation through openai_dart', () {
    test('streams via the compatible endpoint without OpenAI beta headers',
        () async {
      final transport = _transport(
        (_) => Stream<Object?>.fromIterable(<Object?>[
          <String, Object?>{
            'id': 'gen-1',
            'object': 'chat.completion.chunk',
            'model': 'openai/gpt-4o-mini',
            'choices': <Object?>[
              <String, Object?>{
                'index': 0,
                'delta': <String, Object?>{'content': 'ok'},
                'finish_reason': 'stop',
              },
            ],
          },
        ]),
      );
      final events = await OpenRouterAdapter(
        transport: transport,
        credentialStore: await _creds('openrouter'),
      ).stream(request: _request, cancel: CancellationToken()).toList();

      expect(events.whereType<AITextDeltaEvent>().single.delta, 'ok');
      final sent = transport.requests.single;
      expect(sent.uri.path, '/api/v1/chat/completions');
      expect(sent.headers['authorization'], 'Bearer test-key');
      expect(sent.headers.containsKey('openai-beta'), isFalse);
      expect((sent.body! as Map<String, Object?>)['stream'], isTrue);
    });

    test('assembles fragmented tool-call arguments like OpenAI', () async {
      final transport = _transport(
        (_) => Stream<Object?>.fromIterable(<Object?>[
          <String, Object?>{
            'choices': <Object?>[
              <String, Object?>{
                'index': 0,
                'delta': <String, Object?>{
                  'tool_calls': <Object?>[
                    <String, Object?>{
                      'index': 0,
                      'id': 'call_or',
                      'type': 'function',
                      'function': <String, Object?>{
                        'name': 'timeline_edit',
                        'arguments': '{"sta',
                      },
                    },
                  ],
                },
              },
            ],
          },
          <String, Object?>{
            'choices': <Object?>[
              <String, Object?>{
                'index': 0,
                'delta': <String, Object?>{
                  'tool_calls': <Object?>[
                    <String, Object?>{
                      'index': 0,
                      // Compatible gateways repeat the name on later fragments.
                      'function': <String, Object?>{
                        'name': 'timeline_edit',
                        'arguments': 'rt": 4}',
                      },
                    },
                  ],
                },
                'finish_reason': 'tool_calls',
              },
            ],
          },
        ]),
      );
      final events = await OpenRouterAdapter(
        transport: transport,
        credentialStore: await _creds('openrouter'),
      ).stream(request: _request, cancel: CancellationToken()).toList();

      final call = events.whereType<AIToolCallEvent>().single.call;
      expect(call.id, 'call_or');
      expect(call.arguments, <String, Object?>{'start': 4});
    });

    test('model catalog keeps OpenRouter-only metadata', () async {
      final transport = _transport(
        (_) => Stream<Object?>.value(<String, Object?>{
          'data': <Object?>[
            <String, Object?>{
              'id': 'google/gemini-2.5-pro',
              'name': 'Gemini 2.5 Pro',
              'context_length': 1000000,
            },
          ],
        }),
      );
      final models = await OpenRouterAdapter(
        transport: transport,
        credentialStore: await _creds('openrouter'),
      ).getModels(cancel: CancellationToken());

      expect(models.single.displayName, 'Gemini 2.5 Pro');
      expect(models.single.contextWindowTokens, 1000000);
      expect(transport.requests.single.method, 'GET');
    });
  });
}
