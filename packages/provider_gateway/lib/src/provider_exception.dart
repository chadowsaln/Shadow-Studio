import 'package:shadow_contracts/shadow_contracts.dart';

/// Normalized provider/gateway error. Never contains secrets.
class ProviderGatewayException implements Exception {
  const ProviderGatewayException({
    required this.code,
    required this.message,
    required this.retryable,
    this.statusCode,
    this.providerId,
    this.details = const <String, Object?>{},
  });

  final String code; // ShadowErrorCode.provider*
  final String message;
  final bool retryable;
  final int? statusCode;
  final String? providerId;
  final Map<String, Object?> details;

  bool get isAuth =>
      code == ShadowErrorCode.providerAuth ||
      statusCode == 401 ||
      statusCode == 403;
  bool get isRateLimitOrServer =>
      statusCode == 429 || (statusCode != null && statusCode! >= 500);

  @override
  String toString() =>
      'ProviderGatewayException($code: $message, provider=$providerId, status=$statusCode, retryable=$retryable)';
}

class ProviderTimeoutException extends ProviderGatewayException {
  ProviderTimeoutException({super.providerId, Duration? timeout})
    : super(
        code: ShadowErrorCode.providerRateLimit,
        message: 'Provider request timed out',
        retryable: true,
        details: timeout == null
            ? const <String, Object?>{}
            : <String, Object?>{'timeout_ms': timeout.inMilliseconds},
      );
}

/// Maps an HTTP status from a provider onto the gateway's error vocabulary.
///
/// Lives next to the exceptions rather than with the adapters because the SSE
/// bridge needs it too: a provider can answer `200` and put the failure in the
/// stream body.
abstract final class AdapterHttp {
  static ProviderGatewayException fromStatus(
    int status, {
    required String providerId,
    String? message,
  }) {
    if (status == 401 || status == 403) {
      return ProviderGatewayException(
        code: ShadowErrorCode.providerAuth,
        message: message ?? 'Authentication failed',
        retryable: false,
        statusCode: status,
        providerId: providerId,
      );
    }
    if (status == 429 || status >= 500) {
      return ProviderGatewayException(
        code: ShadowErrorCode.providerRateLimit,
        message: message ?? 'Provider temporarily unavailable',
        retryable: true,
        statusCode: status,
        providerId: providerId,
      );
    }
    if (status == 400 || status == 404 || status == 422) {
      return ProviderGatewayException(
        code: ShadowErrorCode.providerUnsupported,
        message: message ?? 'Provider rejected request',
        retryable: false,
        statusCode: status,
        providerId: providerId,
      );
    }
    return ProviderGatewayException(
      code: ShadowErrorCode.providerStreamBroken,
      message: message ?? 'Provider error',
      retryable: status >= 500,
      statusCode: status,
      providerId: providerId,
    );
  }
}

class ProviderCancelledException extends ProviderGatewayException {
  ProviderCancelledException({super.providerId, String? reason})
    : super(
        code: ShadowErrorCode.agentCancelled,
        message: 'Provider request cancelled',
        retryable: false,
        details: reason == null
            ? const <String, Object?>{}
            : <String, Object?>{'reason': reason},
      );
}

class BudgetExceededException extends ProviderGatewayException {
  BudgetExceededException({
    required super.message,
    super.details = const <String, Object?>{},
  }) : super(code: ShadowErrorCode.providerBudgetExceeded, retryable: false);
}

class EgressConsentRequiredException extends ProviderGatewayException {
  EgressConsentRequiredException({required this.resourceRefs, this.purpose})
    : super(
        code: ShadowErrorCode.permApprovalRequired,
        message:
            'Explicit user consent required before sending media/file content to cloud AI provider',
        retryable: false,
        details: const <String, Object?>{'kind': 'egress_consent'},
      );
  final List<String> resourceRefs;
  final String? purpose;
}
