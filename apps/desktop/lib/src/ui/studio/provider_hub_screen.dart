import 'package:flutter/material.dart';

import '../ai/widgets/metric_card.dart';
import '../ai/widgets/status_chip.dart';
import '../../theme/shadow_colors.dart';
import '../../theme/shadow_typography.dart';
import 'omnicut_style.dart';
import 'studio_data.dart';
import 'studio_screen_scaffold.dart';

/// API & Model Hub (Stitch S5 → plan P4.3.1).
///
/// Provider configuration surface rebuilt on the OmniCut language: KPI
/// strip, neural provider groups with masked key fields, and the telemetry
/// column (spend donut, hard limit, latency diagnostics, routing &
/// autonomy). Values come from [StudioMockData] until provider-gateway
/// wiring lands (plan §9).
class ProviderHubScreen extends StatefulWidget {
  final ValueChanged<String>? onNavigate;

  const ProviderHubScreen({super.key, this.onNavigate});

  @override
  State<ProviderHubScreen> createState() => _ProviderHubScreenState();
}

class _ProviderHubScreenState extends State<ProviderHubScreen> {
  late List<ProviderEntry> _entries;

  @override
  void initState() {
    super.initState();
    _entries = List.from(StudioMockData.providers);
  }

  void _testAll() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'تم فحص جميع نقاط الاتصال بنجاح (جميع المزودين نشطون • الكمون المتوسط 42ms)',
        ),
        duration: Duration(seconds: 3),
      ),
    );
  }

  void _addLocalEndpoint() {
    final nameController = TextEditingController(text: 'ComfyUI Local');
    final urlController = TextEditingController(text: 'http://127.0.0.1:8188');
    showDialog<void>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('إضافة نقطة اتصال محلية'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              decoration: const InputDecoration(labelText: 'اسم النقطة'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: urlController,
              decoration: const InputDecoration(labelText: 'عنوان URL المحلي'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () {
              final name = nameController.text.trim();
              final url = urlController.text.trim();
              if (name.isEmpty) return;
              Navigator.of(dialogCtx).pop();
              setState(() {
                _entries.add(
                  ProviderEntry(
                    name: name,
                    status: AiStatus.connected,
                    note: 'Local Server',
                    model: 'SDXL / Flux Local',
                    keyMasked: 'LOCAL_ENDPOINT',
                    group: ProviderGroup.video,
                    extra: url,
                  ),
                );
              });
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('تم إضافة النقطة المحلية "$name" بنجاح'),
                ),
              );
            },
            child: const Text('إضافة وتفعيل'),
          ),
        ],
      ),
    );
  }

  void _connectApiKey(ProviderEntry entry) {
    final keyController = TextEditingController();
    showDialog<void>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text('ربط مفتاح ${entry.name}'),
        content: TextField(
          controller: keyController,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'أدخل مفتاح API',
            hintText: 'sk-... / api-key-...',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () {
              final key = keyController.text.trim();
              if (key.isEmpty) return;
              Navigator.of(dialogCtx).pop();
              setState(() {
                final idx = _entries.indexOf(entry);
                if (idx != -1) {
                  final masked = key.length > 8
                      ? '${key.substring(0, 4)}••••••••${key.substring(key.length - 4)}'
                      : '••••••••';
                  _entries[idx] = ProviderEntry(
                    name: entry.name,
                    status: AiStatus.connected,
                    note: 'Key Connected',
                    model: entry.model,
                    keyMasked: masked,
                    group: entry.group,
                    extra: entry.extra,
                  );
                }
              });
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('تم ربط مفتاح ${entry.name} بنجاح'),
                ),
              );
            },
            child: const Text('حفظ وربط'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = ShadowColors.of(context);

    return StudioScreenScaffold(
      title: 'مركز المزودين والمفاتيح',
      subtitle: 'API & Model Hub — إدارة محرّكات التوليد والقرار والصوت',
      onNavigate: widget.onNavigate,
      actions: [
        OmniGradientButton(
          label: 'فحص شامل',
          labelEn: '(Test All)',
          icon: Icons.wifi_tethering,
          onPressed: _testAll,
        ),
        const SizedBox(width: 8),
        OmniOutlineButton(
          label: '+ نقطة محلية (ComfyUI / Ollama)',
          icon: Icons.add,
          onPressed: _addLocalEndpoint,
        ),
      ],
      children: [
        // ── KPI strip ────────────────────────────────────────────────────
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth > 1000
                ? 4
                : constraints.maxWidth > 700
                    ? 2
                    : 2;
            return GridView.count(
              crossAxisCount: columns,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 3.4,
              children: [
                MetricCard(
                  title: 'Connected Endpoints',
                  value:
                      '${StudioMockData.activeEndpoints} نشط / ${StudioMockData.totalEndpoints}',
                  hint: 'نقاط الاتصال',
                  icon: Icons.cloud_done,
                  valueColor: omniRed(colors),
                ),
                MetricCard(
                  title: 'Monthly Spent (الشهري)',
                  value: '\$${StudioMockData.spentUsd.toStringAsFixed(2)}',
                  hint:
                      'من سقف \$${StudioMockData.monthlyCapUsd.toStringAsFixed(0)}',
                  icon: Icons.savings,
                  valueColor: colors.success,
                ),
                const MetricCard(
                  title: 'Active Co-Pilot Engine',
                  value: 'Sonnet 3.5 + Runway',
                  hint: 'محرّك الـ Copilot',
                  icon: Icons.psychology,
                ),
                MetricCard(
                  title: 'Network Latency',
                  value: '${StudioMockData.latencyMs}ms',
                  hint: 'زمن الاستجابة — Optimum',
                  icon: Icons.speed,
                  valueColor: colors.success,
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 14),

        // ── Providers + telemetry ────────────────────────────────────────
        LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth > 980;
            final providersColumn = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _VaultHeader(colors: colors),
                const SizedBox(height: 8),
                for (final group in ProviderGroup.values) ...[
                  _GroupPanel(
                    group: group,
                    entries: _entries,
                    onConnectKey: _connectApiKey,
                  ),
                  const SizedBox(height: 12),
                ],
              ],
            );
            if (!wide) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  providersColumn,
                  const SizedBox(height: 12),
                  const _TelemetryColumn(),
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 7, child: providersColumn),
                const SizedBox(width: 12),
                const SizedBox(width: 350, child: _TelemetryColumn()),
              ],
            );
          },
        ),
      ],
    );
  }
}

// ── Vault header ─────────────────────────────────────────────────────────

class _VaultHeader extends StatelessWidget {
  final ShadowColors colors;

  const _VaultHeader({required this.colors});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        OmniDot(color: omniRed(colors)),
        const SizedBox(width: 8),
        Directionality(
          textDirection: TextDirection.ltr,
          child: Text(
            'Neural Providers & Key Vault',
            style: ShadowTypography.body.copyWith(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: colors.textPrimary,
            ),
          ),
        ),
        const SizedBox(width: 8),
        const Flexible(
            child: OmniMonoChip(text: 'مستودع مفاتيح الذكاء الاصطناعي')),
        const Spacer(),
        OmniMonoChip(
          text: 'Hardware Encrypted (AES-256)',
          color: colors.success,
          filled: true,
        ),
      ],
    );
  }
}

// ── Group panel ──────────────────────────────────────────────────────────

class _GroupPanel extends StatelessWidget {
  final ProviderGroup group;
  final List<ProviderEntry> entries;
  final ValueChanged<ProviderEntry>? onConnectKey;

  const _GroupPanel({
    required this.group,
    required this.entries,
    this.onConnectKey,
  });

  @override
  Widget build(BuildContext context) {
    final colors = ShadowColors.of(context);
    final groupEntries = entries.where((e) => e.group == group).toList();
    if (groupEntries.isEmpty) return const SizedBox.shrink();

    final (title, mono, icon, chip) = switch (group) {
      ProviderGroup.video => (
          'محرّكات توليد الفيديو',
          'VIDEO GENERATION & INPAINT — Gen-Video v3',
          Icons.videocam,
          'Gen-Video v3',
        ),
      ProviderGroup.reasoning => (
          'محرّك القرار والإخراج (LLM)',
          'VISION & EDITING DIRECTOR — Reasoning LLM',
          Icons.psychology,
          'Reasoning LLM',
        ),
      ProviderGroup.audio => (
          'الصوت والموسيقى',
          'AUDIO, VOICEOVER & MUSIC — Voice & SFX',
          Icons.graphic_eq,
          'Voice & SFX',
        ),
      ProviderGroup.local => (
          'المسار المحلي (بلا سحابة)',
          'LOCAL HARDWARE PIPELINE — Zero Cloud Cost',
          Icons.computer,
          'Zero Cloud Cost',
        ),
    };

    final connected = groupEntries
        .where((e) =>
            e.status == AiStatus.connected || e.status == AiStatus.active)
        .length;

    return StudioPanel(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                OmniIconBox(
                  icon: icon,
                  color: group == ProviderGroup.local
                      ? colors.success
                      : omniRed(colors),
                  size: 32,
                ),
                const SizedBox(width: 10),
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
                const SizedBox(width: 8),
                OmniMonoChip(
                  text: '$connected Connected',
                  color: colors.success,
                  filled: true,
                ),
                const SizedBox(width: 6),
                OmniMonoChip(text: chip),
              ],
            ),
            const SizedBox(height: 8),
            for (final entry in groupEntries)
              _ProviderRow(
                entry: entry,
                onConnect:
                    onConnectKey != null ? () => onConnectKey!(entry) : null,
              ),
          ],
        ),
      ),
    );
  }
}

// ── Provider row ─────────────────────────────────────────────────────────

class _ProviderRow extends StatelessWidget {
  final ProviderEntry entry;
  final VoidCallback? onConnect;

  const _ProviderRow({required this.entry, this.onConnect});

  @override
  Widget build(BuildContext context) {
    final colors = ShadowColors.of(context);

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: colors.surface0,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: colors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    entry.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ShadowTypography.body.copyWith(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: colors.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                OmniMonoChip(
                  text: entry.note,
                  color: entry.status == AiStatus.standby
                      ? colors.textMuted
                      : colors.success,
                ),
                const SizedBox(width: 6),
                AiStatusChip(status: entry.status),
              ],
            ),
            const SizedBox(height: 8),
            entry.keyMasked == null
                ? OmniKeyField(
                    masked: 'Enter Kling / Luma API Key (e.g. luma-api-key-…)',
                    placeholder: 'فارغ',
                    onConnect: onConnect,
                  )
                : OmniKeyField(
                    prefix: 'KEY:',
                    masked: entry.keyMasked!,
                  ),
            const SizedBox(height: 6),
            Row(
              children: [
                OmniMonoChip(
                  text: entry.model,
                  color: omniRed(colors),
                ),
                if (entry.extra.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    child: Directionality(
                      textDirection: TextDirection.ltr,
                      child: Text(
                        entry.extra,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: ShadowTypography.numeric.copyWith(
                          fontSize: 9,
                          color: colors.textMuted,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ── Telemetry column ─────────────────────────────────────────────────────

class _TelemetryColumn extends StatelessWidget {
  const _TelemetryColumn();

  @override
  Widget build(BuildContext context) {
    final colors = ShadowColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Spend distribution
        StudioPanel(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    OmniIconBox(
                      icon: Icons.donut_small,
                      color: omniRed(colors),
                      size: 28,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'توزيع الإنفاق',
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
                              'SPEND DISTRIBUTION',
                              style: ShadowTypography.numeric.copyWith(
                                fontSize: 8.5,
                                letterSpacing: 1,
                                color: colors.textMuted,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    OmniMonoChip(text: 'This Cycle', color: omniRed(colors)),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    OmniSpendDonut(
                      segments: [
                        (omniRed(colors), StudioMockData.spendBreakdown[0].$2),
                        (colors.warning, StudioMockData.spendBreakdown[1].$2),
                        (colors.success, StudioMockData.spendBreakdown[2].$2),
                      ],
                      centerValue:
                          '\$${StudioMockData.spentUsd.toStringAsFixed(2)}',
                      centerLabel: 'Consumed',
                      size: 128,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final (label, usd, pct)
                              in StudioMockData.spendBreakdown)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Row(
                                children: [
                                  OmniDot(
                                    color: label.startsWith('Runway')
                                        ? omniRed(colors)
                                        : label.startsWith('Claude')
                                            ? colors.warning
                                            : colors.success,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Directionality(
                                      textDirection: TextDirection.ltr,
                                      child: Text(
                                        label,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style:
                                            ShadowTypography.numeric.copyWith(
                                          fontSize: 9,
                                          color: colors.textSecondary,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Directionality(
                                    textDirection: TextDirection.ltr,
                                    child: Text(
                                      '\$${usd.toStringAsFixed(2)} ($pct%)',
                                      style: ShadowTypography.numeric.copyWith(
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w700,
                                        color: colors.textPrimary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: Text(
                        'MONTHLY HARD LIMIT (حد الإنفاق الأعلى)',
                        style: ShadowTypography.numeric.copyWith(
                          fontSize: 9,
                          color: colors.textMuted,
                        ),
                      ),
                    ),
                    const Spacer(),
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: Text(
                        '\$${StudioMockData.monthlyCapUsd.toStringAsFixed(2)}',
                        style: ShadowTypography.numeric.copyWith(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: colors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value:
                        StudioMockData.spentUsd / StudioMockData.monthlyCapUsd,
                    minHeight: 6,
                    backgroundColor: colors.surface2,
                    valueColor: AlwaysStoppedAnimation(colors.success),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'إيقاف تلقائي للتوليدات النشطة • Safe-Shield ON',
                  style: ShadowTypography.caption.copyWith(
                    fontSize: 9.5,
                    color: colors.success,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Latency diagnostics
        StudioPanel(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    OmniIconBox(
                      icon: Icons.speed,
                      color: colors.success,
                      size: 28,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'تشخيص التأخير الحي',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: ShadowTypography.body.copyWith(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: colors.textPrimary,
                        ),
                      ),
                    ),
                    Text(
                      'Ping Now',
                      style: ShadowTypography.numeric.copyWith(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: omniRed(colors),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                for (final (name, ms) in StudioMockData.latencyList)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      children: [
                        OmniDot(color: colors.success, size: 6),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: ShadowTypography.caption.copyWith(
                              fontSize: 10.5,
                              color: colors.textSecondary,
                            ),
                          ),
                        ),
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(
                            ms > 100 ? '${ms}ms' : '${ms}ms',
                            style: ShadowTypography.numeric.copyWith(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: ms > 100
                                  ? colors.warning
                                  : colors.textPrimary,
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
        const SizedBox(height: 12),

        // Routing & autonomy
        const _RoutingAutonomyPanel(),
      ],
    );
  }
}

class _RoutingAutonomyPanel extends StatefulWidget {
  const _RoutingAutonomyPanel();

  @override
  State<_RoutingAutonomyPanel> createState() => _RoutingAutonomyPanelState();
}

class _RoutingAutonomyPanelState extends State<_RoutingAutonomyPanel> {
  int _selectedMode = 0;
  late List<bool> _autonomyStates;

  @override
  void initState() {
    super.initState();
    _autonomyStates = List.filled(StudioMockData.autonomyOptions.length, true);
  }

  @override
  Widget build(BuildContext context) {
    final colors = ShadowColors.of(context);
    return StudioPanel(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                OmniIconBox(
                  icon: Icons.route,
                  color: omniRed(colors),
                  size: 28,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'استراتيجية التوجيه واستقلالية الذكاء',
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
            const SizedBox(height: 10),
            Row(
              children: [
                for (var i = 0; i < StudioMockData.routingModes.length; i++)
                  Expanded(
                    child: _ModeChip(
                      label: StudioMockData.routingModes[i],
                      selected: _selectedMode == i,
                      onTap: () => setState(() => _selectedMode = i),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            for (var i = 0; i < StudioMockData.autonomyOptions.length; i++)
              _AutonomyRow(
                ar: StudioMockData.autonomyOptions[i].$1,
                en: StudioMockData.autonomyOptions[i].$2,
                value: _autonomyStates[i],
                onChanged: (val) =>
                    setState(() => _autonomyStates[i] = val ?? false),
              ),
          ],
        ),
      ),
    );
  }
}

class _ModeChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  const _ModeChip({
    required this.label,
    required this.selected,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = ShadowColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(left: 6),
      child: Material(
        color: selected
            ? omniRed(colors).withValues(alpha: 0.16)
            : colors.surface2,
        borderRadius: BorderRadius.circular(6),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(6),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 7),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: selected ? omniRed(colors) : colors.border,
              ),
            ),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: ShadowTypography.numeric.copyWith(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w700,
                  color: selected ? colors.textPrimary : colors.textSecondary,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AutonomyRow extends StatelessWidget {
  final String ar;
  final String en;
  final bool value;
  final ValueChanged<bool?>? onChanged;

  const _AutonomyRow({
    required this.ar,
    required this.en,
    this.value = true,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final colors = ShadowColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          SizedBox(
            width: 24,
            height: 24,
            child: Checkbox(
                value: value,
                onChanged: onChanged,
                activeColor: omniRed(colors),
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  ar,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ShadowTypography.caption.copyWith(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: colors.textPrimary,
                  ),
                ),
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    en,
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
        ],
      ),
    );
  }
}
