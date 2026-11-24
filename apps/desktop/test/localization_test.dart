import 'package:desktop/src/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Localization tests', () {
    testWidgets('loads English localizations and verify strings',
        (tester) async {
      late AppLocalizations l10n;
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) {
              l10n = AppLocalizations.of(context)!;
              return Text(l10n.newProject);
            },
          ),
        ),
      );

      expect(l10n.newProject, 'New Project');
      expect(l10n.timeline, 'Timeline');
      expect(l10n.aiStudio, 'AI Studio');
      expect(l10n.saveProject, 'Save Project');
      expect(find.text('New Project'), findsOneWidget);
    });

    testWidgets('loads Arabic localizations and renders in RTL direction',
        (tester) async {
      late AppLocalizations l10n;
      late TextDirection textDirection;

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ar'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) {
              l10n = AppLocalizations.of(context)!;
              textDirection = Directionality.of(context);
              return Text(l10n.newProject);
            },
          ),
        ),
      );

      expect(textDirection, TextDirection.rtl);
      expect(l10n.newProject, 'مشروع جديد');
      expect(l10n.timeline, 'المخطط الزمني');
      expect(l10n.mediaBin, 'صندوق الوسائط');
      expect(l10n.inspector, 'الفاحص');
      expect(l10n.aiStudio, 'استوديو الذكاء الاصطناعي');
      expect(l10n.exportVideo, 'تصدير الفيديو');
      expect(find.text('مشروع جديد'), findsOneWidget);
    });
  });
}
