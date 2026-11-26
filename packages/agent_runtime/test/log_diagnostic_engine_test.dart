import 'package:shadow_agent_runtime/agent_runtime.dart';
import 'package:test/test.dart';

void main() {
  group('LogDiagnosticEngine', () {
    const engine = LogDiagnosticEngine();

    test('returns clean report on empty or normal logs', () {
      final records = [
        DiagnosticLogRecord(
          timestamp: DateTime.now(),
          level: 'info',
          category: 'editor',
          message: 'Project opened successfully',
        ),
        DiagnosticLogRecord(
          timestamp: DateTime.now(),
          level: 'command',
          category: 'editor',
          message: 'Set playhead to 1000000',
        ),
      ];

      final report = engine.analyzeRecords(records);
      expect(report.hasIssues, isFalse);
      expect(report.hasErrors, isFalse);
      expect(report.errorCount, equals(0));
      expect(report.summary, contains('All systems healthy'));
      expect(report.summaryAr, contains('تعمل بكفاءة'));
    });

    test(
      'diagnoses TOKEN_LIMIT_EXHAUSTED when finishReason is MAX_TOKENS or length',
      () {
        final records = [
          DiagnosticLogRecord(
            timestamp: DateTime.now(),
            level: 'error',
            category: 'agent',
            message:
                'Provider reached token limit (1024 tokens) without completing decision (finish_reason: MAX_TOKENS)',
          ),
        ];

        final report = engine.analyzeRecords(records);
        expect(report.hasIssues, isTrue);
        expect(report.hasErrors, isTrue);
        expect(report.issues.first.code, equals('TOKEN_LIMIT_EXHAUSTED'));
        expect(
          report.issues.first.autoFixType,
          equals(AutoFixType.increaseTokenBudget),
        );
        expect(report.issues.first.titleAr, contains('التوكنات'));
      },
    );

    test(
      'diagnoses CONTENT_SAFETY_BLOCKED when content safety filter triggers',
      () {
        final report = engine.analyzeText(
          '[ERROR] [agent] Provider blocked response due to content safety filters (finish_reason: SAFETY)',
        );

        expect(report.hasIssues, isTrue);
        expect(report.issues.first.code, equals('CONTENT_SAFETY_BLOCKED'));
        expect(
          report.issues.first.autoFixType,
          equals(AutoFixType.sanitizePrompt),
        );
        expect(
          report.issues.first.severity,
          equals(DiagnosticSeverity.critical),
        );
      },
    );

    test(
      'diagnoses TIMELINE_INVARIANTS_VIOLATED when edits attempt overlapping clips',
      () {
        final report = engine.analyzeText(
          '[ERROR] [editor] DocumentInvariants violation: overlapping clips detected on Track 0',
        );

        expect(report.hasIssues, isTrue);
        expect(
          report.issues.first.code,
          equals('TIMELINE_INVARIANTS_VIOLATED'),
        );
        expect(
          report.issues.first.autoFixType,
          equals(AutoFixType.useRippleDelete),
        );
        expect(
          report.issues.first.recommendedFixAr,
          contains('ripple_delete_clip'),
        );
      },
    );

    test('diagnoses TOOL_SCHEMA_MISMATCH when tool arguments are invalid', () {
      final report = engine.analyzeText(
        '[ERROR] [agent] timeline_edit tool call failed: Invalid argument: expected integer ticks for startTick',
      );

      expect(report.hasIssues, isTrue);
      expect(report.issues.first.code, equals('TOOL_SCHEMA_MISMATCH'));
      expect(
        report.issues.first.autoFixType,
        equals(AutoFixType.alignTimelineTicks),
      );
    });

    test(
      'diagnoses PERMISSION_APPROVAL_REQUIRED when high-risk tool is blocked',
      () {
        final report = engine.analyzeText(
          '[WARNING] [agent] Tool execution blocked: permApprovalRequired for export_video',
        );

        expect(report.hasIssues, isTrue);
        expect(
          report.issues.first.code,
          equals('PERMISSION_APPROVAL_REQUIRED'),
        );
        expect(
          report.issues.first.autoFixType,
          equals(AutoFixType.grantApproval),
        );
      },
    );

    test(
      'diagnoses EMPTY_MODEL_RESPONSE when model produces neither text nor tools',
      () {
        final report = engine.analyzeText(
          '[WARNING] [agent] Provider produced no text and no tool calls',
        );

        expect(report.hasIssues, isTrue);
        expect(report.issues.first.code, equals('EMPTY_MODEL_RESPONSE'));
        expect(
          report.issues.first.autoFixType,
          equals(AutoFixType.retryWithNudge),
        );
      },
    );

    test(
      'diagnoses PROVIDER_AUTH_ERROR when API key is missing or unauthorized',
      () {
        final report = engine.analyzeText(
          '[ERROR] [agent] AI provider request failed with 401 Unauthorized: missing API key',
        );

        expect(report.hasIssues, isTrue);
        expect(report.issues.first.code, equals('PROVIDER_AUTH_ERROR'));
        expect(
          report.issues.first.autoFixType,
          equals(AutoFixType.checkProviderApiKey),
        );
      },
    );

    test('deduplicates recurring issues of the same code', () {
      final text = '''
[ERROR] [agent] Provider reached token limit (finish_reason: length)
[ERROR] [agent] Provider reached token limit (finish_reason: length)
[ERROR] [agent] Provider reached token limit (finish_reason: length)
''';

      final report = engine.analyzeText(text);
      expect(report.issues.length, equals(1));
      expect(report.issues.first.code, equals('TOKEN_LIMIT_EXHAUSTED'));
    });
  });
}
