import 'package:shadow_contracts/shadow_contracts.dart';

import '../provider_exception.dart';

export '../provider_exception.dart' show AdapterHttp;

/// Appends [relativePath] to [baseUri] without dropping its last segment.
///
/// `Uri.resolve` treats a base without a trailing slash as a file, so
/// resolving `chat/completions` against `https://api.openai.com/v1` would send
/// the request to `/chat/completions`. Provider base URIs are directories.
Uri resolveProviderEndpoint(Uri baseUri, String relativePath) {
  final path = baseUri.path.endsWith('/') ? baseUri.path : '${baseUri.path}/';
  return baseUri.replace(path: path).resolve(relativePath);
}

/// Returns the gateway error hidden inside a vendor SDK exception.
///
/// Vendor SDKs wrap an injected transport failure in their own exception type;
/// the original error is reachable through that exception's body. Adapters pass
/// it here so provider errors keep their original code and status instead of
/// collapsing into a generic SDK failure.
ProviderGatewayException? unwrapGatewayError(
  Object? candidate, {
  String? providerId,
}) {
  if (candidate is ProviderGatewayException) return candidate;
  if (candidate is CancelledException) {
    return ProviderCancelledException(
      providerId: providerId,
      reason: candidate.reason,
    );
  }
  return null;
}
