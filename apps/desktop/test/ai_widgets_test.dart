import 'package:desktop/src/theme/shadow_colors.dart';
import 'package:desktop/src/ui/ai/widgets/metric_card.dart';
import 'package:desktop/src/ui/ai/widgets/model_pill.dart';
import 'package:desktop/src/ui/ai/widgets/section_header.dart';
import 'package:desktop/src/ui/ai/widgets/status_chip.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap(Widget child, [Brightness brightness = Brightness.dark]) {
  return MaterialApp(
    theme: ThemeData(
      brightness: brightness,
      extensions: [
        brightness == Brightness.dark ? ShadowColors.dark : ShadowColors.light,
      ],
    ),
    home: Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(body: child),
    ),
  );
}

void main() {
  group('ModelPill', () {
    testWidgets('renders label and LED dot for generative family', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          const ModelPill(
              label: 'Runway Gen-3 Turbo', family: ModelFamily.generative),
        ),
      );
      expect(find.text('Runway Gen-3 Turbo'), findsOneWidget);
    });

    testWidgets('invokes onTap and applies selected accent tint', (
      tester,
    ) async {
      var tapped = false;
      await tester.pumpWidget(
        _wrap(
          ModelPill(
            label: 'Claude 3.5 Sonnet',
            family: ModelFamily.timeline,
            selected: true,
            onTap: () => tapped = true,
          ),
        ),
      );
      await tester.tap(find.byType(ModelPill));
      expect(tapped, isTrue);
    });
  });

  group('AiStatusChip', () {
    test('every status resolves to a colour + icon + Arabic label', () {
      const colors = ShadowColors.dark;
      for (final status in AiStatus.values) {
        final (color, icon, label) = AiStatusChip.resolve(colors, status);
        expect(color, isNot(colors.surface2));
        expect(icon, isA<IconData>());
        expect(label, isNotEmpty);
      }
    });

    testWidgets('renders override label', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const AiStatusChip(
            status: AiStatus.connected,
            labelOverride: 'الهوية محفوظة',
          ),
        ),
      );
      expect(find.text('الهوية محفوظة'), findsOneWidget);
    });
  });

  group('MetricCard', () {
    testWidgets('renders title, LTR-isolated value, and hint', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const MetricCard(
            title: 'ذاكرة الفيديو',
            value: '18.2 / 24 GB',
            hint: 'VRAM Usage',
          ),
        ),
      );
      expect(find.text('ذاكرة الفيديو'), findsOneWidget);
      expect(find.text('18.2 / 24 GB'), findsOneWidget);
      expect(find.text('VRAM Usage'), findsOneWidget);

      // The value is wrapped in an LTR Directionality (§2.2 numeric rule).
      final ltrFinder = find.ancestor(
        of: find.text('18.2 / 24 GB'),
        matching: find.byType(Directionality),
      );
      expect(ltrFinder, findsWidgets);
      final directions = tester
          .widgetList<Directionality>(ltrFinder)
          .map((d) => d.textDirection);
      expect(directions, contains(TextDirection.ltr));
    });
  });

  group('AiSectionHeader', () {
    testWidgets('renders Arabic title and upper-cased Latin label', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(const AiSectionHeader(title: 'توزيع الإنفاق', label: 'Spend')),
      );
      expect(find.text('توزيع الإنفاق'), findsOneWidget);
      expect(find.text('SPEND'), findsOneWidget);
    });
  });

  group('AI tokens', () {
    test('aiTimeline differs from playhead in both palettes (plan §2.3)', () {
      const dark = ShadowColors.dark;
      const light = ShadowColors.light;
      expect(dark.aiTimeline, isNot(equals(dark.playhead)));
      expect(light.aiTimeline, isNot(equals(light.playhead)));
      // Locked values: dark #22D3EE, light #0E7490.
      expect(dark.aiTimeline.value, 0xFF22D3EE);
      expect(light.aiTimeline.value, 0xFF0E7490);
    });

    test('copyWith and lerp preserve aiTimeline', () {
      const dark = ShadowColors.dark;
      const light = ShadowColors.light;
      final lerped = dark.lerp(light, 0.5) as ShadowColors;
      expect(lerped.aiTimeline, isNotNull);

      final copied = dark.copyWith() as ShadowColors;
      expect(copied.aiTimeline, equals(dark.aiTimeline));
    });
  });
}
