import 'package:dio/dio.dart';

import '../../features/auth/domain/auth_repository.dart';
import '../../l10n/app_localizations.dart';

enum ApiFailureKind { network, unauthorized, notFound, validation, rateLimited, server, unknown }

class ApiFailure implements Exception {
  const ApiFailure(this.kind, [this.code]);
  final ApiFailureKind kind;

  /// Stable error code from the API body (e.g. `UNSUPPORTED_FILE`), when present.
  final String? code;

  factory ApiFailure.fromDio(DioException e) {
    if (e.type case DioExceptionType.connectionError ||
        DioExceptionType.connectionTimeout ||
        DioExceptionType.receiveTimeout ||
        DioExceptionType.sendTimeout) {
      return const ApiFailure(ApiFailureKind.network);
    }
    final body = e.response?.data;
    final code = body is Map && body['code'] is String ? body['code'] as String : null;
    return ApiFailure(switch (e.response?.statusCode) {
      401 || 403 => ApiFailureKind.unauthorized,
      404 => ApiFailureKind.notFound,
      400 || 422 => ApiFailureKind.validation,
      429 => ApiFailureKind.rateLimited,
      final int s when s >= 500 => ApiFailureKind.server,
      _ => ApiFailureKind.unknown,
    }, code);
  }

  @override
  String toString() => 'ApiFailure($kind)';
}

/// Single place that turns any failure into a user-facing localized message.
String failureMessage(AppLocalizations t, Object error) => switch (error) {
      AuthFailure(kind: AuthFailureKind.invalidCredentials) => t.errInvalidCredentials,
      AuthFailure(kind: AuthFailureKind.emailNotConfirmed) => t.errEmailNotConfirmed,
      AuthFailure(kind: AuthFailureKind.emailTaken) => t.errEmailTaken,
      AuthFailure(kind: AuthFailureKind.weakPassword) => t.errWeakPassword,
      AuthFailure(kind: AuthFailureKind.rateLimited) => t.errRateLimited,
      AuthFailure(kind: AuthFailureKind.network) => t.errNetwork,
      ApiFailure(code: final String c) when _codeMessage(t, c) != null => _codeMessage(t, c)!,
      ApiFailure(kind: ApiFailureKind.network) => t.errNetwork,
      ApiFailure(kind: ApiFailureKind.unauthorized) => t.errSessionExpired,
      ApiFailure(kind: ApiFailureKind.validation) => t.errValidation,
      ApiFailure(kind: ApiFailureKind.rateLimited) => t.errRateLimited,
      ApiFailure(kind: ApiFailureKind.server) => t.errServer,
      _ => t.errUnknown,
    };

String? _codeMessage(AppLocalizations t, String code) => switch (code) {
      'UNSUPPORTED_FILE' => t.errUnsupportedFile,
      'FILE_TOO_LARGE' => t.errFileTooLarge,
      'UPLOAD_LIMIT' || 'RETRY_LIMIT' => t.errUploadLimit,
      'EXTRACTION_IN_PROGRESS' || 'REPORT_EXTRACTING' => t.errExtractionInProgress,
      'GENERATION_IN_PROGRESS' => t.errGenerationInProgress,
      'INVALID_VISIT_DATE' => t.errVisitDate,
      'INVALID_DATE' => t.errInvalidDate,
      'UNIT_MISMATCH' => t.errUnitMismatch,
      'OUT_OF_RANGE' => t.errOutOfRange,
      'PLAN_MEAL_NOT_FOUND' => t.errPlanMealGone,
      'ITEMS_REQUIRED' => t.errNoItems,
      'STORAGE_NOT_CONFIGURED' || 'AI_NOT_CONFIGURED' => t.errPlansUnavailable,
      'PLAN_ACTIVE' => t.errPlanActive,
      'AI_DAILY_LIMIT' => t.errAiDailyLimit,
      'AI_BUDGET_REACHED' => t.errAiBudget,
      'ACCOUNT_DELETE_FAILED' || 'ACCOUNT_DELETE_UNAVAILABLE' => t.errAccountDelete,
      'FAST_RUNNING' => t.errFastRunning,
      'INVALID_START' => t.errFastStart,
      'IMAGE_REQUIRED' => t.errUnsupportedFile,
      'AI_BUSY' || 'AI_UNAVAILABLE' || 'AI_INVALID_OUTPUT' || 'AI_REFUSED' => t.errAiTemporary,
      _ => null,
    };

/// Localized reason an AI extraction failed (plan.failureCode).
String extractionFailureMessage(AppLocalizations t, String? code) => switch (code) {
      'NOT_A_PLAN' => t.failNotAPlan,
      'FILE_UNREADABLE' => t.failUnreadable,
      'AI_BUSY' || 'AI_UNAVAILABLE' || 'INTERRUPTED' => t.failTemporary,
      'AI_NOT_CONFIGURED' => t.errPlansUnavailable,
      'AI_BUDGET_REACHED' => t.errAiBudget,
      _ => t.failGeneric,
    };
