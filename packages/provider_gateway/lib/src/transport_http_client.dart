import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shadow_contracts/shadow_contracts.dart';

import 'provider_exception.dart';
import 'provider_transport.dart';

/// Bridges a vendor SDK's `package:http` client onto a [ProviderTransport].
///
/// Vendor SDKs (`openai_dart`, `anthropic_sdk_dart`, `google_generative_ai`)
/// own request serialization and stream parsing but accept an injected
/// `http.Client`. This adapter keeps the gateway in charge of the wire:
/// credentials, timeouts, cancellation, retries and credential-safe errors all
/// still flow through [ProviderTransport].
///
/// The transport yields decoded events instead of raw bytes, so a response is
/// re-encoded for the SDK as Server-Sent-Events frames. Transport failures are
/// rethrown unchanged; SDKs either surface them directly or wrap them in their
/// own exception whose `body` holds the original error for adapters to unwrap.
///
/// A provider that answers `200` and then reports a failure inside the stream is
/// also turned into a [ProviderGatewayException] here — see [_inBandFailure].
class TransportHttpClient extends http.BaseClient {
  TransportHttpClient({
    required this.transport,
    required this.cancel,
    required this.timeout,
    required this.providerId,
    this.sdkHandlesErrorEvents = false,
    Uri? baseUri,
    String sdkBasePath = '',
  }) : _baseUri = baseUri,
       _sdkBasePath = sdkBasePath;

  final ProviderTransport transport;
  final CancellationToken cancel;
  final Duration timeout;

  /// Provider this bridge serves, stamped onto errors it raises itself.
  final String providerId;

  /// Whether this provider's SDK decodes error envelopes (`type: error`) into a
  /// typed event the adapter maps. When true those frames are left in the stream;
  /// when false they are classified by status like any other error frame.
  final bool sdkHandlesErrorEvents;

  /// Configured provider base URI. When set, it replaces the host, port and
  /// path prefix the SDK builds for itself (Gemini's SDK hard-codes its own).
  final Uri? _baseUri;

  /// Path prefix the SDK prepends on its own, stripped before [_baseUri]'s
  /// prefix is applied.
  final String _sdkBasePath;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    cancel.throwIfCancelled();
    final events = transport.send(
      method: request.method.toUpperCase(),
      uri: _transportUri(request.url),
      headers: Map<String, String>.from(request.headers),
      body: await _requestBody(request),
      stream: true,
      timeout: timeout,
      cancel: cancel,
    );
    return http.StreamedResponse(
      _responseBytes(events),
      200,
      request: request,
      headers: const {'content-type': 'text/event-stream'},
    );
  }

  /// The transport owns the connection; closing an SDK session must not tear
  /// down a transport that other adapters share.
  @override
  void close() {}

  Stream<List<int>> _responseBytes(Stream<Object?> events) async* {
    await for (final event in events) {
      cancel.throwIfCancelled();
      final failure = _inBandFailure(event);
      if (failure != null) throw failure;
      yield _encodeSse(event);
    }
  }

  /// Recognises a provider error delivered inside an otherwise successful
  /// response.
  ///
  /// OpenAI-compatible providers answer `200` and then emit
  /// `{"error": {...}}` (or a `status` field) as a stream frame. The SDK parsers
  /// accept that payload as a chunk with every field empty, so without this the
  /// failure is dropped and the caller sees an empty reply that looks complete.
  /// Mapping it here keeps one classification for every adapter and, because the
  /// stream errors out, the session cannot continue past the frame.
  ///
  /// Error envelopes that this provider's SDK understands (`type: error`) are
  /// left alone: its adapter already maps them, and replacing a provider's own
  /// classification with a status guess would change documented behaviour.
  ProviderGatewayException? _inBandFailure(Object? payload) {
    if (payload is! Map) return null;
    if (sdkHandlesErrorEvents && payload['type'] == 'error') return null;
    final status = payload['status'];
    final error = payload['error'];
    if (error is Map) {
      final code = error['code'];
      return AdapterHttp.fromStatus(
        status is int ? status : (code is int ? code : 500),
        providerId: providerId,
        message: error['message']?.toString(),
      );
    }
    if (status is int && status >= 400) {
      return AdapterHttp.fromStatus(
        status,
        providerId: providerId,
        message: payload['message']?.toString(),
      );
    }
    return null;
  }

  static List<int> _encodeSse(Object? payload) => utf8.encode(
    'data: ${payload is String ? payload : jsonEncode(payload)}\n\n',
  );

  /// Vendor SDKs wrap the injected client in their own retrying client, which
  /// turns every request into a finalized byte stream. The body is therefore read
  /// from the stream rather than from `Request.body`.
  static Future<Object?> _requestBody(http.BaseRequest request) async {
    final bytes = await request.finalize().toBytes();
    if (bytes.isEmpty) return null;
    final body = utf8.decode(bytes, allowMalformed: true);
    try {
      return jsonDecode(body);
    } on FormatException {
      return body;
    }
  }

  Uri _transportUri(Uri sdkUri) {
    final base = _baseUri;
    if (base == null) return sdkUri;
    var path = sdkUri.path;
    if (_sdkBasePath.isNotEmpty && path.startsWith(_sdkBasePath)) {
      path = path.substring(_sdkBasePath.length);
    }
    if (!path.startsWith('/')) path = '/$path';
    final basePath = base.path.endsWith('/')
        ? base.path.substring(0, base.path.length - 1)
        : base.path;
    return base.replace(
      path: '$basePath$path',
      query: sdkUri.hasQuery ? sdkUri.query : null,
    );
  }
}
