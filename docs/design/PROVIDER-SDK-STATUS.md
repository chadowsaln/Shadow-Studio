# Provider SDK status

**Status:** all four providers generate through a vendor SDK  \
**Updated:** 2026-11-18

## Scope

Shadow Studio keeps its provider-neutral `shadow_provider_gateway` contract so
the agent runtime, consent, credentials and accounting have one stable boundary.
Vendor SDK clients live behind adapters; UI code must not construct vendor
clients or send vendor HTTP requests directly.

## Shipped integration

Every adapter builds its vendor SDK client per request and injects a
`TransportHttpClient` — a `package:http` client backed by that adapter's
`ProviderTransport`. The SDK owns request/response schemas, tool-call schemas and
SSE decoding; the gateway keeps credentials, the configured base URI, timeouts,
cancellation, retries and error codes.

| Provider | SDK / owner | Resolved | Generation path | Model catalog |
|---|---|---:|---|---|
| OpenAI | `openai_dart` — community-maintained by davidmigloz, generated from OpenAI's published OpenAPI schema | 0.5.5 | `createChatCompletionStream` | Curated list, no request |
| Anthropic | `anthropic_sdk_dart` — community-maintained by davidmigloz | 0.3.1 | `createMessageStream` | Curated list, no request |
| Gemini | `google_generative_ai` — Google-owned `google-gemini` package (README marks it deprecated in favour of Firebase AI) | 0.4.7 | `generateContentStream` | Curated list, no request |
| OpenRouter | No dedicated SDK; OpenAI-compatible API served through `openai_dart` | 0.5.5 | `createChatCompletionStream` against `/api/v1` | Live `GET /models` through the gateway transport |

Neither `openai_dart` nor `anthropic_sdk_dart` is published by the provider
itself; they are community SDKs generated from the vendors' schemas. Treat an SDK
release as a dependency to review, not as a vendor guarantee.

### Streaming tool calls

Every provider streams tool calls in fragments, and none of them hands the
gateway a usable call directly. Each adapter accumulates fragments and emits one
`AIToolCallEvent` per call, only once the arguments form a complete JSON object:

- OpenAI / OpenRouter: `id`, `name` and `arguments` deltas are joined per
  `index`; a repeated name on later fragments is ignored rather than concatenated.
- Anthropic: the `tool_use` start block opens the call, `input_json_delta`
  fragments are joined, and the call is emitted at `content_block_stop`.
- Gemini: `functionCall` parts are merged per tool name and per occurrence within
  a chunk, so a split call merges while two calls to the same tool stay distinct.

Arguments that never assemble into a JSON object fail as
`providerToolCallMalformed` instead of reaching the agent as an empty or
half-parsed call.

### Finish reason

`finishReason` is part of the gateway contract and carries the provider's wire
spelling, never the SDK's Dart enum name. Each adapter maps its SDK enum through
an exhaustive switch, so a new SDK value has to be mapped rather than leak:

| Provider | Emitted values |
|---|---|
| OpenAI / OpenRouter | `stop`, `length`, `tool_calls`, `content_filter`, `function_call` |
| Anthropic | `end_turn`, `tool_use`, `max_tokens`, `stop_sequence`, then the `stop` terminator at `message_stop` as before |
| Gemini | `STOP`, `MAX_TOKENS`, `SAFETY`, `RECITATION`, `OTHER`, `FINISH_REASON_UNSPECIFIED` |

`adapter_sdk_test.dart` pins the spelling per provider. Without this mapping the
SDK enum names (`toolCalls`, `toolUse`, `maxTokens`) reached the agent runtime.

### In-band error frames

OpenAI-compatible providers answer `200` and then report the failure in the body:
`data: {"error": {...}}`, or a frame with a numeric `status`. The SDK parsers
accept such a payload as a chunk whose every field is empty, so left alone it
would be dropped and a throttled run would read as a successful empty reply —
the regression the pre-SDK adapters did not have, since they mapped the payload
through `AdapterHttp.fromStatus`.

`TransportHttpClient` now does that mapping while it re-encodes SSE, before the
frame can reach an SDK: the frame becomes a `ProviderGatewayException` with the
provider's own status, the pre-SDK code (`providerRateLimit` for `429`/`5xx`,
`providerAuth` for `401`/`403`, `providerUnsupported` for `400`/`404`/`422`,
otherwise `providerStreamBroken`), the message the provider sent, and
`retryable` set the way `AdapterHttp` sets it. The stream errors out at that
frame, so nothing after it is delivered and no session can continue. It lives in
the one component that owns the SSE re-encoding, so every adapter gets it and no
adapter sniffs payloads.

- Anthropic's `type: error` envelope is the exception: its SDK decodes that into
  an `ErrorEvent` the adapter already maps to `providerStreamBroken`
  (non-retryable), so the bridge passes it through (`sdkHandlesErrorEvents`).
- Gemini's in-band error frames used to collapse into `providerStreamBroken`;
  they now carry their real status (for example `429` → `providerRateLimit`,
  retryable) because the bridge classifies them like any other error frame.

`inband_error_test.dart` holds this down over a real socket: a local `HttpServer`
streams partial content and then an error frame, and the test asserts the surfaced
exception, the provider id, the status, retryability and that no completion event
is emitted — for OpenAI and OpenRouter, plus the bare-`status` shape, an
error-only stream (which must not be reported as an empty stream), Anthropic's
error event and Gemini's frame. It also asserts a healthy stream still completes.

### Other drift found, not fixed

Each adapter's pre-SDK stream was compared against the SDK path over real
sockets (the real HTTP transport against a local `HttpServer`) as well as the
mock suite. Text, usage, tool-call assembly/ordering/count and completion events
match. The remaining differences need raw payload access — a second seam inside
the bridge — so they are reported rather than patched:

1. **Legacy `function_call` deltas are gone.** Pre-SDK they produced a tool call
   with unparsed arguments (visible, if unusable); `delta.functionCall` is now
   ignored. Only `finishReason: function_call` still survives.
2. **Chunks carrying `message` instead of `delta` are dropped.** Some
   OpenAI-compatible gateways send the first chunk in non-streaming shape; that
   text now disappears, where the pre-SDK reader fell back to `choice.message`.
3. **Anthropic `message_delta` without `usage` fails the stream.** The SDK
   models the object as required, so omitting it throws inside the SDK and lands
   in `normalizeTransportError` as `providerStreamBroken`, retryable, with the
   generic `Provider transport error` message — the parse cause is discarded.
   Previously the event was skipped and the stop reason still arrived.
4. **Newer Gemini finish reasons abort the stream.** `PROHIBITED_CONTENT`,
   `BLOCKLIST`, `SPII` and `MALFORMED_FUNCTION_CALL` are absent from the SDK's
   `FinishReason`, whose parser throws on unknown values, so a safety-blocked
   response ends as `providerStreamBroken` instead of a completion carrying the
   reason. This is the same class of limit as the schema projection above.

Two further differences are behaviourally inert: OpenAI now iterates every choice
where the pre-SDK reader used `choices.first` (more than one is never requested),
and empty text deltas are suppressed for Anthropic and Gemini where an empty
string could previously be yielded.

The package constraint in `packages/provider_gateway/pubspec.yaml` is `^`-based,
but the versions above are the ones resolved today: current `openai_dart` and
`anthropic_sdk_dart` releases require Dart >=3.12 while the workspace declares
`^3.9.0`, so a toolchain downgrade will move resolution backwards. Pin the lock
rather than assuming latest.

## Known limits of the SDK surface

- **OpenRouter catalog metadata.** `openai_dart` parses `Model` down to
  `id`/`created`/`object`/`owned_by`, dropping OpenRouter's `name` and
  `context_length`, which the model picker shows. Catalog discovery therefore
  stays on the gateway transport; generation still runs through the SDK.
- **Gemini schemas.** `google_generative_ai` describes function parameters with a
  typed `Schema`, so the gateway's closed JSON-schema subset is projected onto it
  (type, description, format, nullable, enum, items, properties, required).
  Nesting is preserved — object → array → object parameters keep their
  `properties`, `items`, `required`, `enum`, `nullable` and `format` structure in
  the outgoing request. Two kinds of keyword are still lost:
  - `additionalProperties: false`, which every built-in tool schema sets, has no
    field in Gemini's `Schema` at all, so it cannot be sent to this provider.
  - Constraints Gemini *does* declare — `minimum`, `maximum`, `minLength`,
    `pattern`, `minItems`/`maxItems` — are not modelled by the Dart SDK's
    `Schema` type, and `FunctionDeclaration` offers no raw-JSON escape hatch in
    0.4.7. Repo tools use `minLength` and `minimum`, so those hints do not reach
    the model. Closing this needs either a newer SDK that exposes
    `parametersJsonSchema` or rewriting the serialized request body inside the
    bridge, which would open a second, less reviewable seam; it is reported here
    rather than worked around. Execution is unaffected: `ToolExecutor` validates
    every call against the *full* schema locally before running a tool.
- **Gemini base URI.** `GenerativeModel` hard-codes the public API host and takes
  no HTTP client base override, so `TransportHttpClient` rewrites the SDK's URI
  onto the configured provider base (including the `/v1beta` prefix).
- **Catalog breadth.** OpenAI, Anthropic and Gemini catalogs stay curated. The
  router resolves capabilities from the catalog before every run, so a live
  catalog call would put a second request in front of each run and let a catalog
  failure fail the run.

## Security and release gate

- API keys remain in the existing encrypted credential store; never serialize
  keys into project files, logs, or UI state. SDKs receive the key only through
  their client constructor, and the bridge passes headers to the transport
  unchanged.
- Provider SDKs are called only behind `provider_gateway`; cancellation,
  timeouts, consent, model capabilities and structured failures remain gateway
  responsibilities. SDK-level transport failures are unwrapped back onto
  `ProviderGatewayException` so auth/rate-limit/status codes survive.
- Before claiming a provider is ready, run its adapter tests with a deterministic
  transport and an explicitly configured live smoke test when an authorized key
  is available. No live credentials are stored in this repo.
- Do not add a server-side credential relay as part of the desktop SDK work.

## Evidence

`packages/provider_gateway/test/adapter_sdk_test.dart` drives each adapter with
provider-native payloads through `MockProviderTransport`, asserting the SDK's
outgoing request shape (paths, headers, bodies, tool declarations) and the
gateway events decoded from SDK output. Tool-call assembly is covered per
provider with argument JSON sliced mid-token, plus parallel calls, a repeated
function name, a missing finish/stop signal, and unparseable arguments.
`packages/provider_gateway/test/inband_error_test.dart` runs the real adapters
through the real HTTP transport against a local `HttpServer` for the in-band
error contract described above. The guard there was verified to be load-bearing:
with the classification disabled, four of its seven tests fail and the healthy
stream control still passes.

`apps/desktop/test/agent_session_provider_test.dart` proves the same path over
real HTTP against a local fake server, including a streamed reply, a provider
timeout and a 5xx failure. The finish-reason spellings above were also observed
end-to-end over a real socket — `tool_calls` (OpenAI and OpenRouter), `tool_use`
then `stop` (Anthropic) and `STOP` (Gemini) — and the drift list is the record of
what that same run showed.

## References checked

- OpenAI Dart package: <https://pub.dev/packages/openai_dart> and repository
  <https://github.com/davidmigloz/ai_clients_dart>
- Anthropic Dart package: <https://pub.dev/packages/anthropic_sdk_dart> and
  repository <https://github.com/davidmigloz/ai_clients_dart>
- Google's Dart Gemini SDK: <https://pub.dev/packages/google_generative_ai>
  and <https://github.com/google-gemini/generative-ai-dart> (deprecated notice)
- OpenRouter OpenAI-compatible API: <https://openrouter.ai/docs/api-reference/overview>
