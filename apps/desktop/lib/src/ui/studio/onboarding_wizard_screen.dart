import 'package:flutter/material.dart';

import '../../theme/shadow_colors.dart';
import '../../theme/shadow_typography.dart';
import 'omnicut_style.dart';
import 'studio_data.dart';
import 'studio_screen_scaffold.dart';

/// Onboarding Wizard (Stitch S2 → plan P4.1.1).
///
/// Four-step first-run setup in the OmniCut language: wide step cards with
/// [Done]/[Active] states, compute-engine grid with GPU stat boxes, canvas
/// ratio cards, and the live-generation preview viewport. Mock until
/// provider-gateway keyring wiring lands (plan §9 F7).
class OnboardingWizardScreen extends StatefulWidget {
  final VoidCallback? onComplete;
  final ValueChanged<String>? onNavigate;

  const OnboardingWizardScreen({super.key, this.onComplete, this.onNavigate});

  @override
  State<OnboardingWizardScreen> createState() => _OnboardingWizardScreenState();
}

class _OnboardingWizardScreenState extends State<OnboardingWizardScreen> {
  int _step = 0;

  static const int stepCount = 4;

  static const List<(String, String, IconData)> stepMeta = [
    ('هوية العمل ونمط الإنتاج', 'Step 1: Workflow Persona', Icons.badge),
    ('الذكاء الاصطناعي والمعالج', 'Step 2: AI Engines & GPU', Icons.bolt),
    ('جسر المحركات المحلية', 'Step 3: Local Bridge', Icons.lan),
    ('الانطلاق إلى الاستوديو', 'Step 4: Launch Workstation', Icons.play_circle),
  ];

  int _personaIndex = 0;
  int _ratioIndex = 0;
  bool _cloudEngines = true;
  bool _localBridge = true;
  bool _requireCopilotConfirmation = true;
  int _cloudModelIndex = 0;
  int _llmIndex = 0;

  @override
  Widget build(BuildContext context) {
    final colors = ShadowColors.of(context);

    return StudioScreenScaffold(
      title: 'معالج الإعداد الأول',
      subtitle: 'OmniCut AI — Synthetic Neural NLE Engine',
      onNavigate: widget.onNavigate,
      footer: Row(
        children: [
          OmniDot(color: colors.success),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              'All Systems Operational',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: ShadowTypography.numeric.copyWith(
                fontSize: 10,
                color: colors.textSecondary,
              ),
            ),
          ),
          const Spacer(),
          OmniOutlineButton(
            label: 'السابق',
            icon: Icons.arrow_forward,
            onPressed: _step > 0 ? () => setState(() => _step--) : null,
          ),
          const SizedBox(width: 8),
          OmniGradientButton(
            label: _step < stepCount - 1 ? 'التالي' : 'الدخول إلى الاستوديو',
            labelEn: _step < stepCount - 1 ? '(Continue to Launch)' : null,
            icon:
                _step < stepCount - 1 ? Icons.arrow_back : Icons.rocket_launch,
            minHeight: 42,
            onPressed: () {
              if (_step < stepCount - 1) {
                setState(() => _step++);
              } else {
                widget.onComplete?.call();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'اكتمل الإعداد — التكامل مع المزودين قادم في P4.3',
                    ),
                  ),
                );
              }
            },
          ),
        ],
      ),
      children: [
        // ── Machine status strip ─────────────────────────────────────────
        Row(
          children: [
            const _StripChip(label: '${StudioMockData.latencyMs}ms'),
            const SizedBox(width: 6),
            const _StripChip(label: 'VRAM: 24.1 GB'),
            const SizedBox(width: 6),
            _StripChip(label: 'CUDA Ready', dot: colors.success),
            const Spacer(),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    'STUDIO V2.4 ENGINE',
                    style: ShadowTypography.numeric.copyWith(
                      fontSize: 9,
                      letterSpacing: 1.2,
                      color: colors.textMuted,
                    ),
                  ),
                ),
                Text(
                  'OMNICUT AI',
                  style: ShadowTypography.title.copyWith(
                    fontSize: 13,
                    color: colors.textPrimary,
                    letterSpacing: 1,
                  ),
                ),
              ],
            ),
            const SizedBox(width: 10),
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                gradient: omniBadgeGradient(colors),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: colors.border),
              ),
              child: Icon(Icons.grid_view, size: 18, color: colors.onAccent),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // ── Step cards ───────────────────────────────────────────────────
        Row(
          children: [
            for (var i = 0; i < stepCount; i++)
              Expanded(
                child: _StepCard(
                  index: i,
                  current: _step,
                  onTap: () => setState(() => _step = i),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),

        // ── Step content ─────────────────────────────────────────────────
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 180),
          child: KeyedSubtree(
            key: ValueKey(_step),
            child: _buildStep(colors),
          ),
        ),
      ],
    );
  }

  Widget _buildStep(ShadowColors colors) {
    switch (_step) {
      case 0:
        return _PersonaStep(
          personaIndex: _personaIndex,
          ratioIndex: _ratioIndex,
          requireConfirmation: _requireCopilotConfirmation,
          onPersona: (i) => setState(() => _personaIndex = i),
          onRatio: (i) => setState(() => _ratioIndex = i),
          onConfirmation: (v) =>
              setState(() => _requireCopilotConfirmation = v),
        );
      case 1:
        return _EnginesStep(
          cloudEngines: _cloudEngines,
          cloudIndex: _cloudModelIndex,
          llmIndex: _llmIndex,
          onCloudEngines: (v) => setState(() => _cloudEngines = v),
          onCloudModel: (i) => setState(() => _cloudModelIndex = i),
          onLlm: (i) => setState(() => _llmIndex = i),
        );
      case 2:
        return _LocalBridgeStep(
          enabled: _localBridge,
          requireConfirmation: _requireCopilotConfirmation,
          onEnabledChanged: (v) => setState(() => _localBridge = v),
          onRequireConfirmationChanged: (v) =>
              setState(() => _requireCopilotConfirmation = v),
        );
      default:
        return const _LaunchStep();
    }
  }
}

// ── Top strip chip ───────────────────────────────────────────────────────

class _StripChip extends StatelessWidget {
  final String label;
  final Color? dot;

  const _StripChip({required this.label, this.dot});

  @override
  Widget build(BuildContext context) {
    final colors = ShadowColors.of(context);
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: colors.surface1,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: colors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (dot != null) ...[
              OmniDot(color: dot!, size: 6),
              const SizedBox(width: 5),
            ],
            Text(
              label,
              style: ShadowTypography.numeric.copyWith(
                fontSize: 10,
                color: colors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Step card ────────────────────────────────────────────────────────────

class _StepCard extends StatelessWidget {
  final int index;
  final int current;
  final VoidCallback? onTap;

  const _StepCard({
    required this.index,
    required this.current,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = ShadowColors.of(context);
    final (title, en, icon) = _OnboardingWizardScreenState.stepMeta[index];
    final isCurrent = index == current;
    final isDone = index < current;

    final stateColor = isCurrent
        ? omniRed(colors)
        : isDone
            ? colors.success
            : colors.textMuted;
    final stateEn = isCurrent
        ? '[Active]'
        : isDone
            ? '[Done]'
            : '[Pending]';

    return Material(
      color: colors.surface1,
      child: InkWell(
        onTap: onTap,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 4),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          decoration: BoxDecoration(
            color: isCurrent ? omniRed(colors).withValues(alpha: 0.08) : null,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: isCurrent
                  ? omniRed(colors).withValues(alpha: 0.7)
                  : colors.border,
              width: isCurrent ? 1.5 : 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: stateColor.withValues(alpha: 0.16),
                  border: Border.all(color: stateColor),
                ),
                child: Icon(
                  isDone
                      ? Icons.check
                      : isCurrent
                          ? icon
                          : Icons.circle_outlined,
                  size: 15,
                  color: stateColor,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ShadowTypography.caption.copyWith(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: isCurrent
                            ? colors.textPrimary
                            : colors.textSecondary,
                      ),
                    ),
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: Text(
                        '$en $stateEn',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: ShadowTypography.numeric.copyWith(
                          fontSize: 8.5,
                          color: stateColor,
                        ),
                      ),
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
}

// ── Section header (panel-level, OmniCut style) ──────────────────────────

class _PanelHeader extends StatelessWidget {
  final String title;
  final String mono;
  final IconData icon;
  final Color? iconColor;
  final Widget? trailing;

  const _PanelHeader({
    required this.title,
    required this.mono,
    required this.icon,
    this.iconColor,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final colors = ShadowColors.of(context);
    final c = iconColor ?? omniRed(colors);

    return Row(
      children: [
        OmniIconBox(icon: icon, color: c, size: 30),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: ShadowTypography.body.copyWith(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: colors.textPrimary,
                ),
              ),
              Directionality(
                textDirection: TextDirection.ltr,
                child: Text(
                  mono,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ShadowTypography.numeric.copyWith(
                    fontSize: 8.5,
                    letterSpacing: 0.8,
                    color: colors.textMuted,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}

// ── Step 1: Persona ──────────────────────────────────────────────────────

class _PersonaStep extends StatelessWidget {
  final int personaIndex;
  final int ratioIndex;
  final bool requireConfirmation;
  final ValueChanged<int> onPersona;
  final ValueChanged<int> onRatio;
  final ValueChanged<bool> onConfirmation;

  const _PersonaStep({
    required this.personaIndex,
    required this.ratioIndex,
    required this.requireConfirmation,
    required this.onPersona,
    required this.onRatio,
    required this.onConfirmation,
  });

  static const List<(String, String, IconData)> personas = [
    (
      'مخرج سينمائي ومونتير VFX',
      'Filmmaker & VFX Director Preset',
      Icons.theaters,
    ),
    ('صانع محتوى سوشيال', 'Vertical / Reels Preset', Icons.videocam),
    ('معلّم وبودكاست', 'Talking-Head Preset', Icons.mic),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = ShadowColors.of(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth > 860;
        final personaColumn = StudioPanel(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _PanelHeader(
                  title: 'ملف الشخصي للنمط',
                  mono: 'WORKFLOW PERSONA PRESETS',
                  icon: Icons.badge,
                ),
                const SizedBox(height: 8),
                for (var i = 0; i < personas.length; i++)
                  _SelectableCard(
                    selected: personaIndex == i,
                    onTap: () => onPersona(i),
                    child: Row(
                      children: [
                        OmniIconBox(
                          icon: personas[i].$3,
                          color: omniRed(colors),
                          size: 34,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                personas[i].$1,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: ShadowTypography.body.copyWith(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: colors.textPrimary,
                                ),
                              ),
                              Directionality(
                                textDirection: TextDirection.ltr,
                                child: Text(
                                  personas[i].$2,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: ShadowTypography.numeric.copyWith(
                                    fontSize: 9,
                                    color: colors.textMuted,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (personaIndex == i)
                          Icon(Icons.check_circle,
                              size: 17, color: colors.success),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        );

        final ratioPanel = StudioPanel(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _PanelHeader(
                  title: 'إعداد مساحة اللوح الرأسية',
                  mono: 'DEFAULT CANVAS RATIO',
                  icon: Icons.crop,
                  iconColor: colors.success,
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    for (var i = 0; i < StudioMockData.canvasRatios.length; i++)
                      Expanded(
                        child: _RatioCard(
                          ratio: StudioMockData.canvasRatios[i],
                          selected: ratioIndex == i,
                          onTap: () => onRatio(i),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        );

        final autonomyPanel = StudioPanel(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _PanelHeader(
                  title: 'مستوى استقلالية المساعد الذكي',
                  mono: 'CO-PILOT AUTONOMY',
                  icon: Icons.tune,
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'طلب تأكيد المونتير قبل أي قص فني',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: ShadowTypography.body.copyWith(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: colors.textPrimary,
                            ),
                          ),
                          Directionality(
                            textDirection: TextDirection.ltr,
                            child: Text(
                              'Require Co-pilot confirmation before mutating NLE cuts',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: ShadowTypography.numeric.copyWith(
                                fontSize: 8.5,
                                color: colors.textMuted,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Switch(
                      value: requireConfirmation,
                      onChanged: onConfirmation,
                      activeThumbColor: omniRed(colors),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surface0,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: colors.border),
                  ),
                  child: Row(
                    children: [
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: Text(
                          'OpenColorIO v2 (ACES 1.3)',
                          style: ShadowTypography.numeric.copyWith(
                            fontSize: 10,
                            color: colors.success,
                          ),
                        ),
                      ),
                      const Spacer(),
                      Text(
                        ':Color Space Pipeline',
                        style: ShadowTypography.numeric.copyWith(
                          fontSize: 9,
                          color: colors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );

        if (!wide) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              personaColumn,
              const SizedBox(height: 12),
              ratioPanel,
              const SizedBox(height: 12),
              autonomyPanel,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: personaColumn),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ratioPanel,
                  const SizedBox(height: 12),
                  autonomyPanel,
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

// ── Step 2: Engines ──────────────────────────────────────────────────────

class _EnginesStep extends StatelessWidget {
  final bool cloudEngines;
  final int cloudIndex;
  final int llmIndex;
  final ValueChanged<bool> onCloudEngines;
  final ValueChanged<int> onCloudModel;
  final ValueChanged<int> onLlm;

  const _EnginesStep({
    required this.cloudEngines,
    required this.cloudIndex,
    required this.llmIndex,
    required this.onCloudEngines,
    required this.onCloudModel,
    required this.onLlm,
  });

  @override
  Widget build(BuildContext context) {
    final colors = ShadowColors.of(context);

    return StudioPanel(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _PanelHeader(
              title: 'محرّكات التوليد',
              mono: 'COMPUTE ENGINE GRID',
              icon: Icons.memory,
              trailing: OmniMonoChip(
                text: 'هوية العمل محفوظة',
                color: colors.success,
                filled: true,
              ),
            ),
            const SizedBox(height: 10),

            // Local dedicated GPU card.
            _EngineCard(
              colors: colors,
              header: Row(
                children: [
                  Expanded(
                    child: Text(
                      'المعالج الرسومي المحلي (Local Dedicated GPU)',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ShadowTypography.body.copyWith(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: colors.textPrimary,
                      ),
                    ),
                  ),
                  OmniMonoChip(
                    text: 'مُفعّل ونشط',
                    color: colors.success,
                    filled: true,
                  ),
                ],
              ),
              body: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: Text(
                          'NVIDIA GeForce RTX 4090 • 24GB GDDR6X',
                          style: ShadowTypography.numeric.copyWith(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: colors.success,
                          ),
                        ),
                      ),
                      const Spacer(),
                      OmniMonoChip(
                        text: 'Zero-Cloud Cost %100',
                        color: colors.success,
                        filled: true,
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      for (final (label, value) in StudioMockData.gpuStats)
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(left: 6),
                            child: OmniStatBox(label: label, value: value),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),

            // Cloud diffusion card.
            _EngineCard(
              colors: colors,
              header: Row(
                children: [
                  Expanded(
                    child: Text(
                      'محرّك التوليد السحابي (Cloud Diffusion)',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ShadowTypography.body.copyWith(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: colors.textPrimary,
                      ),
                    ),
                  ),
                  OmniMonoChip(
                    text: 'Ping: ${StudioMockData.latencyMs}ms',
                    color: omniRed(colors),
                    filled: true,
                  ),
                  const SizedBox(width: 6),
                  Switch(
                      value: cloudEngines,
                      onChanged: onCloudEngines,
                      activeThumbColor: omniRed(colors)),
                ],
              ),
              body: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: _TokenVaultField(),
                      ),
                      const SizedBox(width: 8),
                      OmniGradientButton(
                        label: 'فحص الاتصال',
                        labelEn: '(Ping)',
                        icon: Icons.wifi_tethering,
                        onPressed: () {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                  'الاتصال بمحرّك السحابة نشط (Ping: 42ms • Runway Gen-3 Ready)'),
                              duration: Duration(seconds: 2),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _ModelChoice(
                          title: 'Runway Gen-3 Turbo',
                          subtitle: 'Fast Frame Infill • 120fps',
                          selected: cloudIndex == 0,
                          onTap: () => onCloudModel(0),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _ModelChoice(
                          title: 'Sora Real-World v2',
                          subtitle: 'High Coherence • Anamorphic',
                          selected: cloudIndex == 1,
                          onTap: () => onCloudModel(1),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),

            // Director LLM card.
            _EngineCard(
              colors: colors,
              header: Row(
                children: [
                  Expanded(
                    child: Text(
                      'عقل التحليل الدرامي والتعظيم الذكي (Director LLM Reasoning)',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ShadowTypography.body.copyWith(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: colors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              body: Row(
                children: [
                  Expanded(
                    child: _ModelChoice(
                      title: 'Claude 3.5 Sonnet',
                      subtitle: 'عقل الإخراج، والتحليل الدرامي وزوايا المونتاج',
                      badge: 'موصى به',
                      selected: llmIndex == 0,
                      onTap: () => onLlm(0),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _ModelChoice(
                      title: 'GPT-4o Omnimodal',
                      subtitle:
                          'استجابة أسرع مع دعم تحليل الصوت للـ Sound Design',
                      badge: 'قيد الانتظار',
                      selected: llmIndex == 1,
                      onTap: () => onLlm(1),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EngineCard extends StatelessWidget {
  final ShadowColors colors;
  final Widget header;
  final Widget body;

  const _EngineCard({
    required this.colors,
    required this.header,
    required this.body,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colors.surface2.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          header,
          const SizedBox(height: 10),
          body,
        ],
      ),
    );
  }
}

class _TokenVaultField extends StatefulWidget {
  const _TokenVaultField();

  @override
  State<_TokenVaultField> createState() => _TokenVaultFieldState();
}

class _TokenVaultFieldState extends State<_TokenVaultField> {
  bool _revealed = false;

  @override
  Widget build(BuildContext context) {
    final colors = ShadowColors.of(context);
    return Container(
      constraints: const BoxConstraints(minHeight: 34),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: colors.surface0,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        children: [
          Text(
            'Bearer Token / Secure Vault',
            style: ShadowTypography.numeric.copyWith(
              fontSize: 9.5,
              color: colors.textMuted,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Text(
                _revealed
                    ? 'rwy_live_948f29c011e749a37b'
                    : '••••••••••••••••••••••••',
                style: ShadowTypography.numeric.copyWith(
                  fontSize: 11,
                  color: colors.textSecondary,
                ),
              ),
            ),
          ),
          IconButton(
            icon: Icon(
              _revealed
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined,
              size: 14,
            ),
            color: colors.textMuted,
            tooltip: _revealed ? 'إخفاء' : 'إظهار',
            constraints: const BoxConstraints(
              minWidth: 26,
              minHeight: 26,
            ),
            padding: EdgeInsets.zero,
            onPressed: () => setState(() => _revealed = !_revealed),
          ),
        ],
      ),
    );
  }
}

class _ModelChoice extends StatelessWidget {
  final String title;
  final String subtitle;
  final String? badge;
  final bool selected;
  final VoidCallback onTap;

  const _ModelChoice({
    required this.title,
    required this.subtitle,
    this.badge,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = ShadowColors.of(context);
    return Material(
      color:
          selected ? omniRed(colors).withValues(alpha: 0.10) : colors.surface0,
      borderRadius: BorderRadius.circular(6),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: selected ? omniRed(colors) : colors.border,
            ),
          ),
          child: Row(
            children: [
              Icon(
                selected ? Icons.radio_button_checked : Icons.radio_button_off,
                size: 13,
                color: selected ? omniRed(colors) : colors.textMuted,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: ShadowTypography.caption.copyWith(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: colors.textPrimary,
                            ),
                          ),
                        ),
                        if (badge != null) ...[
                          const SizedBox(width: 4),
                          OmniMonoChip(
                            text: badge!,
                            color:
                                selected ? omniRed(colors) : colors.textMuted,
                          ),
                        ],
                      ],
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ShadowTypography.caption.copyWith(
                        fontSize: 9,
                        color: colors.textMuted,
                      ),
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
}

// ── Step 3: Local bridge ─────────────────────────────────────────────────

class _LocalBridgeStep extends StatelessWidget {
  final bool enabled;
  final bool requireConfirmation;
  final ValueChanged<bool> onEnabledChanged;
  final ValueChanged<bool> onRequireConfirmationChanged;

  const _LocalBridgeStep({
    required this.enabled,
    required this.requireConfirmation,
    required this.onEnabledChanged,
    required this.onRequireConfirmationChanged,
  });

  @override
  Widget build(BuildContext context) {
    final colors = ShadowColors.of(context);

    return StudioPanel(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _PanelHeader(
              title: 'جسر التوليد المحلي',
              mono: 'COMFYUI LOCAL BRIDGE',
              icon: Icons.lan,
              trailing: OmniMonoChip(
                text: enabled ? 'CONNECTED • 0.8ms' : 'OFFLINE',
                color: enabled ? colors.success : colors.textMuted,
                filled: true,
              ),
            ),
            const SizedBox(height: 10),
            _SelectableCard(
              selected: enabled,
              onTap: () => onEnabledChanged(!enabled),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      OmniIconBox(
                        icon: Icons.computer,
                        color: colors.success,
                        size: 30,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'ComfyUI على المحلي (بلا تكلفة سحابية)',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: ShadowTypography.body.copyWith(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: colors.textPrimary,
                          ),
                        ),
                      ),
                      Switch(
                        value: enabled,
                        onChanged: onEnabledChanged,
                        activeThumbColor: omniRed(colors),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Container(
                    constraints: const BoxConstraints(minHeight: 34),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: colors.surface0,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: colors.border),
                    ),
                    child: Row(
                      children: [
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(
                            'ws://127.0.0.1:8188/omnicut-stream',
                            style: ShadowTypography.numeric.copyWith(
                              fontSize: 11,
                              color: omniRed(colors),
                            ),
                          ),
                        ),
                        const Spacer(),
                        OmniDot(
                          color: enabled ? colors.success : colors.textMuted,
                          size: 8,
                        ),
                        const SizedBox(width: 8),
                        OmniOutlineButton(
                          label: 'إعداد العنق (Test)',
                          onPressed: () {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                    'تم اختبار الجسر المحلي 127.0.0.1:8188: متصل وجاهز'),
                                duration: Duration(seconds: 2),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            // Material wrapper so the SwitchListTile ink assertion holds
            // inside the decorated panel (StudioPanel paints a fill).
            Material(
              type: MaterialType.transparency,
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: requireConfirmation,
                onChanged: onRequireConfirmationChanged,
                activeThumbColor: omniRed(colors),
                title: Text(
                  'طلب تأكيد المونتير قبل تعديل الـ timeline',
                  style: ShadowTypography.body.copyWith(
                    fontSize: 12,
                    color: colors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  'Require Co-pilot confirmation before mutating NLE timeline cuts',
                  style: ShadowTypography.caption.copyWith(
                    fontSize: 10,
                    color: colors.textSecondary,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Step 4: Launch ───────────────────────────────────────────────────────

class _LaunchStep extends StatelessWidget {
  const _LaunchStep();

  @override
  Widget build(BuildContext context) {
    final colors = ShadowColors.of(context);

    return StudioPanel(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _PanelHeader(
              title: 'جاهز للانطلاق',
              mono: 'LIVE GENERATION VIEWPORT PREVIEW',
              icon: Icons.rocket_launch,
              trailing: OmniMonoChip(
                text: 'All Systems Operational',
                color: colors.success,
                filled: true,
              ),
            ),
            const SizedBox(height: 10),
            const OmniPreviewViewport(
              gradient: [
                Color(0xFF1A0709),
                Color(0xFF7A1E24),
                Color(0xFFFF4D4D),
              ],
              rec: 'REC • 4K 23.976fps',
              lut: 'LUT: ACES_Film_Contrast',
              timecode: 'TC 00:04:18:12',
              aspect: 21 / 9,
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                OmniMonoChip(
                  text: 'الهوية محفوظة',
                  color: colors.success,
                  filled: true,
                ),
                OmniMonoChip(
                  text: 'ربط المفاتيح — P4.3',
                  color: colors.warning,
                  filled: true,
                ),
                OmniMonoChip(
                  text: 'اختبار الجسر — P4.3',
                  color: colors.warning,
                  filled: true,
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'تم إعداد الهوية والمحرّكات. الخطوة الأخيرة تكمل الربط الفعلي مع '
              'المفاتيح والجسر المحلي (P4.3) قبل الدخول إلى الاستوديو.',
              style: ShadowTypography.caption.copyWith(
                fontSize: 10.5,
                color: colors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Shared selectable card ───────────────────────────────────────────────

class _SelectableCard extends StatelessWidget {
  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  const _SelectableCard({
    required this.selected,
    required this.onTap,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final colors = ShadowColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: selected
            ? omniRed(colors).withValues(alpha: 0.10)
            : colors.surface2,
        borderRadius: BorderRadius.circular(6),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(6),
          child: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: selected ? omniRed(colors) : colors.border,
              ),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

// ── Ratio card ───────────────────────────────────────────────────────────

class _RatioCard extends StatelessWidget {
  final (String, String, String, bool) ratio;
  final bool selected;
  final VoidCallback onTap;

  const _RatioCard({
    required this.ratio,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = ShadowColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(left: 6),
      child: Material(
        color: selected
            ? omniRed(colors).withValues(alpha: 0.10)
            : colors.surface2,
        borderRadius: BorderRadius.circular(6),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(6),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: selected ? omniRed(colors) : colors.border,
              ),
            ),
            child: Column(
              children: [
                OmniMonoChip(
                  text: ratio.$1,
                  color: selected ? omniRed(colors) : colors.textSecondary,
                  filled: selected,
                ),
                const SizedBox(height: 4),
                Text(
                  ratio.$2,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ShadowTypography.caption.copyWith(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: colors.textPrimary,
                  ),
                ),
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    ratio.$3,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ShadowTypography.caption.copyWith(
                      fontSize: 8.5,
                      color: colors.textMuted,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
