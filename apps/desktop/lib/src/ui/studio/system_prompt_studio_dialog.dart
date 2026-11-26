import 'package:flutter/material.dart';

import '../../theme/shadow_colors.dart';
import '../../theme/shadow_typography.dart';
import 'omnicut_style.dart';

/// System Prompt Studio (Stitch S8 → plan P4.3.2).
///
/// Modal editor in the OmniCut language: director prompt textarea with
/// generation-meta strip, live sandbox with teal run action, streaming
/// response preview with TTFT/Total/Speed, and the four handshake
/// indicators. Wire-up to provider-gateway streaming is deferred per
/// plan §9.
class SystemPromptStudioDialog extends StatefulWidget {
  final String initialPrompt;
  final ValueChanged<String>? onSave;

  const SystemPromptStudioDialog({
    super.key,
    this.initialPrompt = _defaultPrompt,
    this.onSave,
  });

  static const String _defaultPrompt =
      'أنت مدير مونتاج (Director) داخل Shadow Studio. حلّل المشهد والمقطع واقترح '
      'نقاط قطع (Cut) عند النبض الإيقاعي (BPM Drop)، مع الحفاظ على الخيوط '
      'السرديّة. قدّم الاستجابة كـ JSON بصيغة تاجات القطع، مع سبب اختصار لكل قطع.';

  @override
  State<SystemPromptStudioDialog> createState() =>
      _SystemPromptStudioDialogState();
}

class _SystemPromptStudioDialogState extends State<SystemPromptStudioDialog> {
  late final TextEditingController _promptController;
  late final TextEditingController _testController;
  bool _running = false;
  String _streamedResponse = '';
  int _selectedTemplateIndex = 0;

  static const _promptTemplates = <(String, String)>[
    (
      'Cyberpunk Director',
      'أنت مدير مونتاج (Cyberpunk Director) متخصص في الإيقاع السريع والتناقض اللوني النيوني. ركز على القطع الحاد مع الإيقاع الإلكتروني وتأثيرات Glitch والانتقالات الخاطفة.',
    ),
    (
      'Cinematic Realism',
      'أنت مخرج سينمائي واقعي (Cinematic Realism). ركز على اللقطات التأسيسية الطويلة، والانتقالات الناعمة المبنية على حركة الكاميرا والعمق البصري الطبيعي بدون مؤثرات صارخة.',
    ),
    (
      'Fast Reels',
      'أنت خبير مونتاج الفيديوهات القصيرة (Fast Reels 9:16). اجذب انتباه المشاهد في أول ثانيتين، مع قطع كل 1-2 ثانية متزامن مع دقات الموسيقى واستخدام نصوص بارزة.',
    ),
  ];

  @override
  void initState() {
    super.initState();
    _promptController = TextEditingController(text: widget.initialPrompt);
    _testController = TextEditingController();
  }

  @override
  void dispose() {
    _promptController.dispose();
    _testController.dispose();
    super.dispose();
  }

  Future<void> _runTest() async {
    if (_testController.text.trim().isEmpty || _running) return;
    setState(() {
      _running = true;
      _streamedResponse = '';
    });
    // Mocked streaming delay — real streaming lands with provider-gateway
    // wiring (plan P4.3.2). Kept short so tests don't rely on timing.
    await Future<void>.delayed(const Duration(milliseconds: 120));
    if (!mounted) return;
    setState(() {
      _running = false;
      _streamedResponse =
          '[AI Co-Pilot Live]: رصدت Beat Drop عند 00:02:14:18 — أقترح قطع '
          'متزامن (Match Cut) مع تسريع 0.5× للإطارات الثلاثة التالية وترجيع '
          'LUT أحمر داكن خفيف.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = ShadowColors.of(context);

    return Dialog(
      backgroundColor: colors.surface1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: colors.border),
      ),
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Container(
          width: 720,
          constraints: const BoxConstraints(maxHeight: 620),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ── Header ─────────────────────────────────────────────
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(color: colors.border),
                  ),
                ),
                child: Row(
                  children: [
                    OmniIconBox(
                      icon: Icons.psychology,
                      color: omniRed(colors),
                      size: 36,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  'استوديو System Prompt',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: ShadowTypography.title.copyWith(
                                    fontSize: 14,
                                    color: colors.textPrimary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              const OmniMonoChip(
                                text: 'Model Diagnostic & Prompt Studio',
                              ),
                            ],
                          ),
                          Text(
                            'Anthropic Claude 3.5 Sonnet (Director Co-pilot)',
                            style: ShadowTypography.caption.copyWith(
                              fontSize: 10.5,
                              color: colors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    OmniMonoChip(
                      text: 'متصل • 42ms',
                      color: colors.success,
                      filled: true,
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, size: 18),
                      color: colors.textSecondary,
                      tooltip: 'إغلاق',
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // ── Prompt editor ──────────────────────────────────────
                      Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                OmniIconBox(
                                  icon: Icons.edit_note,
                                  color: omniRed(colors),
                                  size: 26,
                                ),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    'محرّر موجّه المخرج (Custom Director Prompt)',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: ShadowTypography.body.copyWith(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: colors.textPrimary,
                                    ),
                                  ),
                                ),
                                const Spacer(),
                                const OmniMonoChip(
                                    text: 'v2.4 Active Override'),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (var i = 0;
                                    i < _promptTemplates.length;
                                    i++)
                                  InkWell(
                                    onTap: () {
                                      setState(() {
                                        _selectedTemplateIndex = i;
                                        _promptController.text =
                                            _promptTemplates[i].$2;
                                      });
                                    },
                                    borderRadius: BorderRadius.circular(4),
                                    child: OmniMonoChip(
                                      text: _promptTemplates[i].$1,
                                      color: _selectedTemplateIndex == i
                                          ? omniRed(colors)
                                          : null,
                                      filled: _selectedTemplateIndex == i,
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            TextField(
                              controller: _promptController,
                              maxLines: 5,
                              style: ShadowTypography.body.copyWith(
                                fontSize: 12,
                                color: colors.textPrimary,
                              ),
                              decoration: _fieldDecoration(colors),
                            ),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Flexible(
                                  child: Directionality(
                                    textDirection: TextDirection.ltr,
                                    child: Text(
                                      'Temp: 0.4',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: ShadowTypography.numeric.copyWith(
                                        fontSize: 9.5,
                                        color: colors.textSecondary,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Flexible(
                                  child: Directionality(
                                    textDirection: TextDirection.ltr,
                                    child: Text(
                                      'Max Tokens: 40%',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: ShadowTypography.numeric.copyWith(
                                        fontSize: 9.5,
                                        color: colors.textSecondary,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                OmniDot(color: colors.success, size: 6),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Directionality(
                                    textDirection: TextDirection.ltr,
                                    child: Text(
                                      'Streaming: Active',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: ShadowTypography.numeric.copyWith(
                                        fontSize: 9.5,
                                        color: colors.success,
                                      ),
                                    ),
                                  ),
                                ),
                                const Spacer(),
                                Flexible(
                                  child: Directionality(
                                    textDirection: TextDirection.ltr,
                                    child: Text(
                                      'Context: 18.4k / 200k',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: ShadowTypography.numeric.copyWith(
                                        fontSize: 9.5,
                                        color: colors.textMuted,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                SizedBox(
                                  width: 46,
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(3),
                                    child: LinearProgressIndicator(
                                      value: 0.09,
                                      minHeight: 4,
                                      backgroundColor: colors.surface2,
                                      valueColor: AlwaysStoppedAnimation(
                                        omniRed(colors),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),

                      // ── Sandbox ────────────────────────────────────────────
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: colors.surface2.withValues(alpha: 0.5),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: colors.border),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  OmniIconBox(
                                    icon: Icons.science,
                                    color: omniRed(colors),
                                    size: 26,
                                  ),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Text(
                                      'حقل اختبار النموذج',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: ShadowTypography.body.copyWith(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: colors.textPrimary,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  const OmniMonoChip(
                                      text: 'Live Prompt Sandbox'),
                                  const Spacer(),
                                  Directionality(
                                    textDirection: TextDirection.ltr,
                                    child: Text(
                                      'Latency: 42ms ping',
                                      style: ShadowTypography.numeric.copyWith(
                                        fontSize: 9,
                                        color: omniRed(colors),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: _testController,
                                      style: ShadowTypography.body.copyWith(
                                        fontSize: 12,
                                        color: colors.textPrimary,
                                      ),
                                      decoration: _fieldDecoration(
                                        colors,
                                        hint:
                                            'أدخل أمرًا مثل: قص عند النبض الأول…',
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  OmniGradientButton(
                                    label: 'تشغيل',
                                    labelEn: '(Run Test)',
                                    icon: Icons.play_arrow,
                                    color: omniRed(colors),
                                    onPressed:
                                        _running ? null : () => _runTest(),
                                  ),
                                ],
                              ),
                              if (_streamedResponse.isNotEmpty || _running) ...[
                                const SizedBox(height: 8),
                                Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: colors.surface0,
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(color: colors.border),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Icon(
                                            Icons.bolt,
                                            size: 12,
                                            color: omniRed(colors),
                                          ),
                                          const SizedBox(width: 5),
                                          Directionality(
                                            textDirection: TextDirection.ltr,
                                            child: Text(
                                              'Streaming Response Preview',
                                              style: ShadowTypography.numeric
                                                  .copyWith(
                                                fontSize: 9,
                                                color: colors.textMuted,
                                              ),
                                            ),
                                          ),
                                          const Spacer(),
                                          Directionality(
                                            textDirection: TextDirection.ltr,
                                            child: Text(
                                              'TTFT: 240ms • Total: 620ms • 84 tok/s',
                                              style: ShadowTypography.numeric
                                                  .copyWith(
                                                fontSize: 9,
                                                color: colors.textSecondary,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        _running
                                            ? '… بث الاستجابة'
                                            : _streamedResponse,
                                        style:
                                            ShadowTypography.numeric.copyWith(
                                          fontSize: 11,
                                          color: colors.textPrimary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),

                      // ── Handshake indicators ───────────────────────────────
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                        child: Wrap(
                          spacing: 14,
                          runSpacing: 6,
                          children: [
                            for (final check in const [
                              'SSL Handshake',
                              'API Key Validated',
                              'Function Calling Supported',
                              'Timeline JSON Schema Verified',
                            ])
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.check_circle,
                                    size: 13,
                                    color: colors.success,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    check,
                                    style: ShadowTypography.numeric.copyWith(
                                      fontSize: 9.5,
                                      color: colors.success,
                                    ),
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // ── Footer ─────────────────────────────────────────────
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: colors.border)),
                ),
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        'لم يُنفَّذ أي نداء فعلي — محاكاة واجهة فقط',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: ShadowTypography.caption.copyWith(
                          fontSize: 10,
                          color: colors.textMuted,
                        ),
                      ),
                    ),
                    const Spacer(),
                    OmniOutlineButton(
                      label: 'إلغاء',
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                    const SizedBox(width: 8),
                    OmniGradientButton(
                      label: 'حفظ وتطبيق',
                      labelEn: '(Save & Apply)',
                      icon: Icons.check,
                      onPressed: () {
                        widget.onSave?.call(_promptController.text.trim());
                        Navigator.of(context)
                            .pop(_promptController.text.trim());
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  InputDecoration _fieldDecoration(
    ShadowColors colors, {
    String? hint,
  }) {
    OutlineInputBorder border(Color c) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: BorderSide(color: c),
        );
    return InputDecoration(
      hintText: hint,
      hintStyle: ShadowTypography.caption.copyWith(color: colors.textMuted),
      filled: true,
      fillColor: colors.surface0,
      border: border(colors.border),
      enabledBorder: border(colors.border),
      focusedBorder: border(omniRed(colors)),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 10,
        vertical: 10,
      ),
    );
  }
}
