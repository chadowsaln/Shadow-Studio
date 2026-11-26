import 'package:meta/meta.dart';

/// Severity level of a diagnosed issue.
enum DiagnosticSeverity { info, warning, error, critical }

/// Actionable automated or guided fix type for a diagnosed issue.
enum AutoFixType {
  none,
  increaseTokenBudget,
  retryWithNudge,
  grantApproval,
  useRippleDelete,
  alignTimelineTicks,
  checkProviderApiKey,
  sanitizePrompt,
}

/// A specific diagnosed issue extracted from execution logs.
@immutable
class DiagnosticIssue {
  const DiagnosticIssue({
    required this.code,
    required this.severity,
    required this.title,
    required this.titleAr,
    required this.description,
    required this.descriptionAr,
    required this.recommendedFix,
    required this.recommendedFixAr,
    this.evidence,
    this.autoFixType = AutoFixType.none,
  });

  final String code;
  final DiagnosticSeverity severity;
  final String title;
  final String titleAr;
  final String description;
  final String descriptionAr;
  final String recommendedFix;
  final String recommendedFixAr;
  final String? evidence;
  final AutoFixType autoFixType;

  @override
  String toString() => '[$severity] $code: $title\n  Fix: $recommendedFix';
}

/// Standardized log record used for diagnostics.
@immutable
class DiagnosticLogRecord {
  const DiagnosticLogRecord({
    required this.timestamp,
    required this.level,
    required this.category,
    required this.message,
    this.details,
  });

  final DateTime timestamp;
  final String level;
  final String category;
  final String message;
  final String? details;
}

/// Comprehensive report resulting from log diagnosis.
@immutable
class DiagnosticReport {
  const DiagnosticReport({
    required this.timestamp,
    required this.issues,
    required this.analyzedCount,
  });

  final DateTime timestamp;
  final List<DiagnosticIssue> issues;
  final int analyzedCount;

  bool get hasIssues => issues.isNotEmpty;
  bool get hasErrors => issues.any(
    (i) =>
        i.severity == DiagnosticSeverity.error ||
        i.severity == DiagnosticSeverity.critical,
  );

  int get errorCount => issues
      .where(
        (i) =>
            i.severity == DiagnosticSeverity.error ||
            i.severity == DiagnosticSeverity.critical,
      )
      .length;

  int get warningCount =>
      issues.where((i) => i.severity == DiagnosticSeverity.warning).length;

  String get summary {
    if (issues.isEmpty) {
      return 'All systems healthy. No model or runtime anomalies detected.';
    }
    return 'Detected ${issues.length} issue(s): $errorCount error(s), $warningCount warning(s).';
  }

  String get summaryAr {
    if (issues.isEmpty) {
      return 'جميع الأنظمة والعمليات تعمل بكفاءة. لا توجد أخطاء مسجلة.';
    }
    return 'تم رصد ${issues.length} ملاحظة: $errorCount أخطاء، $warningCount تحذيرات.';
  }
}

/// Engine that analyzes logs, traces, and model execution outputs to diagnose
/// issues and provide automated actionable fixes.
class LogDiagnosticEngine {
  const LogDiagnosticEngine();

  /// Analyzes a list of structured [DiagnosticLogRecord]s.
  DiagnosticReport analyzeRecords(List<DiagnosticLogRecord> records) {
    final issues = <DiagnosticIssue>[];
    final seenCodes = <String>{};

    for (final record in records) {
      final combined = '${record.message}\n${record.details ?? ''}'
          .toLowerCase();
      final level = record.level.toLowerCase();

      // 1. Token Limit Exhaustion
      if (combined.contains('finish_reason: max_tokens') ||
          combined.contains('finish_reason: length') ||
          combined.contains('reached token limit')) {
        _addIssueOnce(
          issues,
          seenCodes,
          DiagnosticIssue(
            code: 'TOKEN_LIMIT_EXHAUSTED',
            severity: DiagnosticSeverity.error,
            title: 'Provider token limit reached before decision finished',
            titleAr: 'نفاد عدد التوكنات المتاحة للنموذج قبل اكتمال الاستجابة',
            description:
                'The model ran out of output tokens before completing its tool calls or decision payload.',
            descriptionAr:
                'استنفذ النموذج الحد الأقصى للتوكنات المسموحة قبل إتمام استدعاء الأدوات أو صياغة القرار.',
            recommendedFix:
                'Increase maxOutputTokens (e.g. to 4096) and break the plan into more granular 1-tool steps.',
            recommendedFixAr:
                'ارفع قيمة maxOutputTokens (مثلاً إلى 4096) وجزّئ الخطة إلى خطوات أصغر تنفذ أداة واحدة في كل مرة.',
            evidence: record.details ?? record.message,
            autoFixType: AutoFixType.increaseTokenBudget,
          ),
        );
      }

      // 2. Safety / Content Filter Block
      if (combined.contains('finish_reason: safety') ||
          combined.contains('content_filter') ||
          combined.contains('recitation') ||
          combined.contains('blocked response due to content safety')) {
        _addIssueOnce(
          issues,
          seenCodes,
          DiagnosticIssue(
            code: 'CONTENT_SAFETY_BLOCKED',
            severity: DiagnosticSeverity.critical,
            title: 'Model response blocked by provider safety filters',
            titleAr: 'تم حجب استجابة النموذج بواسطة فلاتر الأمان والمحتوى',
            description:
                'The AI provider safety guardrails intervened and blocked the output for this prompt.',
            descriptionAr:
                'تدخلت فلاتر الأمان لدى مزود النموذج وحجبت الاستجابة لاشتباه في مخالفة معايير المحتوى.',
            recommendedFix:
                'Rephrase the prompt or instructions to use neutral editing terminology, and avoid flagged words.',
            recommendedFixAr:
                'أعد صياغة التوجيه أو الأوامر باستخدام مصطلحات محايدة وتجنب الكلمات الحساسة.',
            evidence: record.details ?? record.message,
            autoFixType: AutoFixType.sanitizePrompt,
          ),
        );
      }

      // 3. Empty Response / No Tools
      if (combined.contains('produced no text and no tool calls') ||
          combined.contains('previous turn produced no response')) {
        _addIssueOnce(
          issues,
          seenCodes,
          DiagnosticIssue(
            code: 'EMPTY_MODEL_RESPONSE',
            severity: DiagnosticSeverity.warning,
            title: 'Model returned empty response without tool calls',
            titleAr: 'أعاد النموذج رداً فارغاً دون استدعاء أي أداة',
            description:
                'The AI model failed to produce either tool calls or textual completion in its turn.',
            descriptionAr:
                'لم يقم النموذج بتوليد أي نص أو استدعاء أي أداة من الأدوات المتاحة أثناء دوره.',
            recommendedFix:
                'Trigger an auto-nudge with explicit available tools or fallback to the deterministic planner.',
            recommendedFixAr:
                'استخدم التنبيه التلقائي (Auto-Nudge) مع حصر الأدوات المتاحة أو التحول للمخطط البديل التلقائي.',
            evidence: record.details ?? record.message,
            autoFixType: AutoFixType.retryWithNudge,
          ),
        );
      }

      // 4. Timeline Invariants Violations
      if (combined.contains('timelineinvariants') ||
          combined.contains('overlapping clips') ||
          combined.contains('documentinvariants') ||
          combined.contains('invariants violated')) {
        _addIssueOnce(
          issues,
          seenCodes,
          DiagnosticIssue(
            code: 'TIMELINE_INVARIANTS_VIOLATED',
            severity: DiagnosticSeverity.error,
            title:
                'Timeline edit attempted an invalid overlap or constraint violation',
            titleAr:
                'محاولة تعديل غير صالحة على الخط الزمني خرقت قواعد التراكب أو الفواصل',
            description:
                'An edit operation placed clips into overlapping ranges on a single track or used invalid timestamps.',
            descriptionAr:
                'حاولت العملية وضع مقاطع متداخلة على نفس المسار أو استخدام توقيتات غير متناسقة.',
            recommendedFix:
                'Use ripple_delete_clip to close gaps cleanly, or ensure new clips start at clip.endTick.',
            recommendedFixAr:
                'استخدم أمر ripple_delete_clip لحذف الفجوات بأمان، أو تأكد من بدء المقاطع عند نهاية المقطع السابق.',
            evidence: record.details ?? record.message,
            autoFixType: AutoFixType.useRippleDelete,
          ),
        );
      }

      // 5. Schema / Tool Argument Mismatches
      if (combined.contains('invalid argument') ||
          combined.contains('schema_validator') ||
          combined.contains('unrecognized operation type') ||
          combined.contains('missing required parameter')) {
        _addIssueOnce(
          issues,
          seenCodes,
          DiagnosticIssue(
            code: 'TOOL_SCHEMA_MISMATCH',
            severity: DiagnosticSeverity.error,
            title: 'Tool call arguments failed schema validation',
            titleAr: 'فشل التحقق من معاملات استدعاء الأداة وفق المخطط النوعي',
            description:
                'The arguments generated by the model did not match the tool registry JSON schema contract.',
            descriptionAr:
                'المعاملات التي ولّدها النموذج لا تطابق العقد المعتمد للأداة (مثل إرسال ثوانٍ بدل ميكروثواني ticks).',
            recommendedFix:
                'Feed the exact ToolResult error message back into the model context and ask it to rectify types.',
            recommendedFixAr:
                'قم بتمرير رسالة خطأ الأداة التفصيلية إلى سياق النموذج ليعيد صياغة المعاملات بالأنواع الصحيحة.',
            evidence: record.details ?? record.message,
            autoFixType: AutoFixType.alignTimelineTicks,
          ),
        );
      }

      // 6. Permission & Approval Denial
      if (combined.contains('permapprovalrequired') ||
          combined.contains('approval denied') ||
          combined.contains('approval required')) {
        _addIssueOnce(
          issues,
          seenCodes,
          DiagnosticIssue(
            code: 'PERMISSION_APPROVAL_REQUIRED',
            severity: DiagnosticSeverity.warning,
            title: 'Tool execution blocked pending human approval',
            titleAr: 'تم تعليق تنفيذ الأداة بانتظار موافقة المستخدم',
            description:
                'The model requested a high-risk operation (file modification or export) requiring an explicit approval token.',
            descriptionAr:
                'طلب النموذج تنفيذ أداة حساسة (تعديل ملفات أو تصدير) تتطلب توكن موافقة صريح من المستخدم.',
            recommendedFix:
                'Approve the pending request in the UI, or grant temporary authorization in test harness.',
            recommendedFixAr:
                'قم بالموافقة على الطلب المعلق في الواجهة، أو استخدم توكن موافقة صريح في بيئة الاختبار.',
            evidence: record.details ?? record.message,
            autoFixType: AutoFixType.grantApproval,
          ),
        );
      }

      // 7. Provider Credentials & Authentication Failure
      if (combined.contains('providerunsupported') ||
          combined.contains('missing api key') ||
          combined.contains('401 unauthorized') ||
          combined.contains('403 forbidden') ||
          combined.contains('could not load ai settings')) {
        _addIssueOnce(
          issues,
          seenCodes,
          DiagnosticIssue(
            code: 'PROVIDER_AUTH_ERROR',
            severity: DiagnosticSeverity.critical,
            title: 'AI Provider authentication failed or API key missing',
            titleAr: 'فشل المصادقة مع مزود الذكاء الاصطناعي أو مفتاح API مفقود',
            description:
                'Unable to reach AI provider because the credential store has no valid key or request was rejected.',
            descriptionAr:
                'تعذر الاتصال بالمزود نظراً لعدم توفر مفتاح API صالح أو رفض الخادم للطلب.',
            recommendedFix:
                'Open Provider Hub in Studio settings and configure a valid API key for the selected provider.',
            recommendedFixAr:
                'افتح نافذة مزودي الخدمة (Provider Hub) وأدخل مفتاح API صالح للمزود المحدد.',
            evidence: record.details ?? record.message,
            autoFixType: AutoFixType.checkProviderApiKey,
          ),
        );
      }

      // 8. Generic Uncaught Error
      if (level == 'error' && issues.isEmpty) {
        _addIssueOnce(
          issues,
          seenCodes,
          DiagnosticIssue(
            code: 'SYSTEM_ERROR',
            severity: DiagnosticSeverity.error,
            title: 'Uncaught system or runtime exception',
            titleAr: 'خطأ برمجي غير معالج في النظام أو بيئة التشغيل',
            description: record.message,
            descriptionAr:
                'حدث استثناء غير متوقع أثناء معالجة الأمر: ${record.message}',
            recommendedFix:
                'Inspect the full stack trace details and verify engine state.',
            recommendedFixAr: 'راجع تفاصيل السجل وتأكد من استقرار حالة المحرك.',
            evidence: record.details,
          ),
        );
      }
    }

    return DiagnosticReport(
      timestamp: DateTime.now().toUtc(),
      issues: List<DiagnosticIssue>.unmodifiable(issues),
      analyzedCount: records.length,
    );
  }

  /// Parses raw textual logs (e.g., from a file or stdout) and diagnoses them.
  DiagnosticReport analyzeText(String rawLogs) {
    if (rawLogs.trim().isEmpty) {
      return DiagnosticReport(
        timestamp: DateTime.now().toUtc(),
        issues: const [],
        analyzedCount: 0,
      );
    }

    final lines = rawLogs.split('\n');
    final records = <DiagnosticLogRecord>[];

    for (var i = 0; i < lines.length; i++) {
      final line = lines[i].trim();
      if (line.isEmpty) continue;

      var level = 'info';
      var category = 'system';
      if (line.contains('[ERROR]') ||
          line.contains('error:') ||
          line.contains('FailDecision')) {
        level = 'error';
      } else if (line.contains('[WARNING]') || line.contains('warning:')) {
        level = 'warning';
      } else if (line.contains('[COMMAND]') || line.contains('tool_calls')) {
        level = 'command';
      } else if (line.contains('[AGENT]') || line.contains('provider')) {
        level = 'agent';
        category = 'agent';
      }

      records.add(
        DiagnosticLogRecord(
          timestamp: DateTime.now().toUtc(),
          level: level,
          category: category,
          message: line,
        ),
      );
    }

    return analyzeRecords(records);
  }

  void _addIssueOnce(
    List<DiagnosticIssue> issues,
    Set<String> seenCodes,
    DiagnosticIssue issue,
  ) {
    if (!seenCodes.contains(issue.code)) {
      seenCodes.add(issue.code);
      issues.add(issue);
    }
  }
}
