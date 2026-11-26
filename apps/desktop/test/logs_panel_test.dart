import 'package:desktop/src/logger/editor_logger.dart';
import 'package:desktop/src/theme/shadow_theme.dart';
import 'package:desktop/src/ui/logs/logs_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('EditorLogger', () {
    late EditorLogger logger;

    setUp(() {
      logger = EditorLogger(maxEntries: 5);
    });

    test('logs entries across levels and categories', () {
      logger.info('Project loaded', category: LogCategory.editor);
      logger.command('Split clip at 00:00:05');
      logger.agent('Generated 3-step editing plan');
      logger.warning('Low disk space', category: LogCategory.system);
      logger.error('FFmpeg exited with error 1',
          category: LogCategory.render, details: 'Invalid codec');

      expect(logger.entries.length, equals(5));
      expect(logger.errorCount, equals(1));
      expect(logger.warningCount, equals(1));

      final export = logger.exportPlainText();
      expect(export, contains('[INFO]'));
      expect(export, contains('[COMMAND]'));
      expect(export, contains('[AGENT]'));
      expect(export, contains('[WARNING]'));
      expect(export, contains('[ERROR]'));
      expect(export, contains('Details: Invalid codec'));
    });

    test('bounds history to maxEntries', () {
      for (int i = 0; i < 10; i++) {
        logger.info('Message $i');
      }

      expect(logger.entries.length, equals(5));
      expect(logger.entries.first.message, equals('Message 5'));
      expect(logger.entries.last.message, equals('Message 9'));
    });

    test('clears all recorded entries', () {
      logger.info('Hello');
      logger.error('Oops');
      expect(logger.entries.length, equals(2));

      logger.clear();
      expect(logger.entries.isEmpty, isTrue);
      expect(logger.errorCount, equals(0));
    });
  });

  group('LogsPanel widget', () {
    late EditorLogger testLogger;

    setUp(() {
      testLogger = EditorLogger();
      testLogger.info('Welcome to Shadow Studio', category: LogCategory.system);
      testLogger.command('Add clip to track V1');
      testLogger.agent('AI analyzed speech transcript');
      testLogger.warning('High memory usage', category: LogCategory.system);
      testLogger.error('Export failed',
          category: LogCategory.render, details: 'Code 234: Unknown muxer');
    });

    Widget createSubject() {
      return MaterialApp(
        theme: ShadowTheme.dark(),
        home: Scaffold(
          body: SizedBox(
            width: 400,
            height: 600,
            child: LogsPanel(logger: testLogger),
          ),
        ),
      );
    }

    testWidgets('renders all logs initially', (tester) async {
      await tester.pumpWidget(createSubject());
      await tester.pumpAndSettle();

      expect(find.text('Console Log'), findsOneWidget);
      expect(find.text('Welcome to Shadow Studio'), findsOneWidget);
      expect(find.text('Add clip to track V1'), findsOneWidget);
      expect(find.text('AI analyzed speech transcript'), findsOneWidget);
      expect(find.text('High memory usage'), findsOneWidget);
      expect(find.text('Export failed'), findsOneWidget);
    });

    testWidgets('filters by Commands chip', (tester) async {
      await tester.pumpWidget(createSubject());
      await tester.pumpAndSettle();

      await tester.tap(find.text('Commands'));
      await tester.pumpAndSettle();

      expect(find.text('Add clip to track V1'), findsOneWidget);
      expect(find.text('AI analyzed speech transcript'), findsNothing);
      expect(find.text('Export failed'), findsNothing);
    });

    testWidgets('filters by Errors chip', (tester) async {
      await tester.pumpWidget(createSubject());
      await tester.pumpAndSettle();

      await tester.tap(find.text('Errors'));
      await tester.pumpAndSettle();

      expect(find.text('Export failed'), findsOneWidget);
      expect(find.text('Add clip to track V1'), findsNothing);
    });

    testWidgets('searches logs dynamically', (tester) async {
      await tester.pumpWidget(createSubject());
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'speech');
      await tester.pumpAndSettle();

      expect(find.text('AI analyzed speech transcript'), findsOneWidget);
      expect(find.text('Add clip to track V1'), findsNothing);
    });

    testWidgets('expands error details on tap', (tester) async {
      await tester.pumpWidget(createSubject());
      await tester.pumpAndSettle();

      expect(find.text('Code 234: Unknown muxer'), findsNothing);

      await tester.tap(find.text('Export failed'));
      await tester.pumpAndSettle();

      expect(find.text('Code 234: Unknown muxer'), findsOneWidget);
    });

    testWidgets('clears logs when clear button is tapped', (tester) async {
      await tester.pumpWidget(createSubject());
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.delete_sweep));
      await tester.pumpAndSettle();

      expect(find.text('No logs recorded yet'), findsOneWidget);
      expect(testLogger.entries.isEmpty, isTrue);
    });

    testWidgets('opens diagnostics dialog and analyzes errors on tap',
        (tester) async {
      testLogger.error(
        'Provider reached token limit (1024 tokens) (finish_reason: MAX_TOKENS)',
        category: LogCategory.agent,
      );

      await tester.pumpWidget(createSubject());
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('diagnose_and_fix_button')));
      await tester.pumpAndSettle();

      expect(find.textContaining('تشخيص السجلات'), findsOneWidget);
      expect(find.textContaining('TOKEN_LIMIT_EXHAUSTED'), findsOneWidget);
      expect(find.textContaining('نفاد عدد التوكنات'), findsOneWidget);
    });
  });
}
