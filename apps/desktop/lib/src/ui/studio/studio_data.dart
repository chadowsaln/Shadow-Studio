import 'package:flutter/material.dart';

import '../ai/widgets/status_chip.dart';

/// Static demo data for the AI Studio screens (AI-STUDIO-UI-PLAN P4.1/P4.3).
///
/// These are explicitly **mock** values so the UI can be built and tested
/// before the provider-gateway / agent-runtime wiring lands. Every consumer
/// must keep reading through this file so swapping to live contracts is a
/// single-file change.
abstract final class StudioMockData {
  // ── Launcher hero ──────────────────────────────────────────────────────
  static const String greeting = 'مرحبًا مجددًا، أحمد';
  static const String roleLabel = 'المونتير الرئيسي';
  static const String heroDescription =
      'OmniCut AI Workspace — مركز إنشاء واستيراد مشاريع المونتاج '
      'الذكية، توليد المشاهد السينمائية، وإدارة الحزم الدفنية.';
  static const List<String> heroStatus = [
    'Runway Gen-3 • Sonnet',
    'RTX 4090: 18.2 / 24 GB',
  ];

  static const List<String> autoProjectSuggestions = [
    'مشاهد سينما',
    'لقطة جوية',
    'ريلز عمودي',
    'حزمة مسلسل قصير',
    'مقدمة 4K',
  ];

  static const List<QuickSuggestion> quickSuggestions = [
    QuickSuggestion(
      title: 'اختبار Prompt المخصص',
      subtitle: 'اختبار وتحرير زوايا المخرج (Lab)',
      icon: Icons.science,
    ),
    QuickSuggestion(
      title: 'مكتبة LUTs السينمائية 3D',
      subtitle: 'أكثر من 150 طبقة تصحيح ألوان جاهزة',
      icon: Icons.palette,
    ),
    QuickSuggestion(
      title: 'عزل الصوت والموسيقى اللحظي',
      subtitle: 'Stem Splitter • بذرة لتراكب الحزم',
      icon: Icons.equalizer,
    ),
  ];

  static const String engineVersion = 'OmniCut Engine v4.8.2-PRO';
  static const String engineStatus = 'Up to date';

  // ── Hardware telemetry ─────────────────────────────────────────────────
  static const double workspaceUsedGb = 48.2;
  static const double workspaceTotalGb = 250;
  static const String workspaceDrive = 'NVMe RAID • كاش 1.2 TB';
  static const String gpuName = 'NVIDIA GeForce RTX 4090';
  static const String gpuTemp = '54 °C';
  static const String vramUsage = '18.2 / 24 GB';
  static const String cudaLoad = '42% Active';
  static const String planLabel = 'خطة Studio Pro • تجديد شهري تلقائي';

  // ── Pathways ───────────────────────────────────────────────────────────
  static const List<Pathway> pathways = [
    Pathway(
      title: 'استيراد ملف خارجي',
      subtitle:
          'إدخال ملف خارجي حقيقي (FCPXML/EDL/XML) مع تكامل في المونتاج وربط الأصول بالاستوديو',
      icon: Icons.swap_horiz,
      action: 'Ingest Project',
      tag: 'FCP / Resolve / PR',
    ),
    Pathway(
      title: 'توليد ومونتاج كامل',
      subtitle:
          'تأليف مقاطع فيديوية طويلة مع مراحل وثائقية متعددة وتنسيق سينمائي محكم',
      icon: Icons.auto_awesome,
      action: 'Full Gen Script',
      tag: 'Generative V3',
    ),
    Pathway(
      title: 'عمودي / ريلز يوتيوب',
      subtitle:
          'مشروع 9:16 للتوليد السريع القائم بذاته مع حركة جاهزة بدقة 1080×1920',
      icon: Icons.smartphone,
      action: 'Auto-Beat Sync',
      tag: 'Vertical 9:16',
    ),
    Pathway(
      title: 'مشروع تسلسل جديد',
      subtitle:
          'New Blank 4K Master بمقياس ACEScg، معدل إطارات عالٍ، ملف واحد ProRes 4444XQ',
      icon: Icons.videocam,
      action: 'Master Timeline',
      tag: '4K UHD • 60fps',
    ),
  ];

  // ── Recent projects ────────────────────────────────────────────────────
  static const List<RecentProject> recentProjects = [
    RecentProject(
      name: 'Cyberpunk_NeoTokyo_Teaser_v3',
      badge: 'HDR10 4K UHD • 60fps',
      meta: 'آخر تعديل: منذ 42 دقيقة • Runway Gen-3 + Claude 3.5',
      sizeGb: '4.2 GB',
      timecode: '05:40:12',
      actionLabel: 'متابعة المونتاج',
      gradient: [Color(0xFF2B0A10), Color(0xFF8C1D2F), Color(0xFFFF4D4D)],
    ),
    RecentProject(
      name: 'Desert_Drone_Commercial_Ad',
      badge: 'ProRes 16:9',
      meta: 'في الطابور: منذ 15 دقيقة • GPU 94%',
      sizeGb: '6.0 GB',
      timecode: '01:30:00',
      actionLabel: 'فتح المشروع',
      gradient: [Color(0xFF230A0C), Color(0xFF7A1E28), Color(0xFFE5484D)],
    ),
    RecentProject(
      name: 'SciFi_Wormhole_VFX_Short',
      badge: 'Anamorphic 2.39:1',
      meta: 'لم يُفتح: منذ 3 أيام • Compositing Node Graph',
      sizeGb: '3.1 GB',
      timecode: '02:14:08',
      actionLabel: 'عرض النتيجة',
      gradient: [Color(0xFF14060A), Color(0xFF5A1420), Color(0xFFC1121F)],
    ),
    RecentProject(
      name: 'Podcast_Interview_Highlights_9x16',
      badge: 'Shorts 9:16',
      meta: 'آخر تعديل: منذ 11:20 • Auto-Captions v2.4',
      sizeGb: '680 MB',
      timecode: '00:58:15',
      actionLabel: 'حرّر النتيجة',
      gradient: [Color(0xFF1E1210), Color(0xFF6E2A22), Color(0xFFB4544A)],
      vertical: true,
    ),
  ];

  // ── Provider hub ───────────────────────────────────────────────────────
  static const List<ProviderEntry> providers = [
    ProviderEntry(
      name: 'Runway Gen-3 Alpha / Turbo',
      group: ProviderGroup.video,
      status: AiStatus.active,
      keyMasked: 'rwk_••••••••••••1f42',
      model: 'Gen-3 Turbo (HQ Motion)',
      note: 'Active Director',
      extra: 'Webhook: https://api.omnicut.ai/v1/wh/rwy_live • رصيد 1,240s',
    ),
    ProviderEntry(
      name: 'OpenAI Sora Video Engine v1.2',
      group: ProviderGroup.video,
      status: AiStatus.connected,
      keyMasked: 'sk-••••••••••••9ac3',
      model: '4K Cinema Master',
      note: 'Connected',
      extra: 'Fallback to Runway: مُفعّل',
    ),
    ProviderEntry(
      name: 'Kling AI & Luma Dream Machine',
      group: ProviderGroup.video,
      status: AiStatus.standby,
      keyMasked: null,
      model: 'Standby',
      note: 'Standby',
      extra: 'أدخل المفتاح للربط',
    ),
    ProviderEntry(
      name: 'Anthropic Claude 3.5 Sonnet',
      group: ProviderGroup.reasoning,
      status: AiStatus.active,
      keyMasked: 'ANTHROPIC_KEY: ••••••••••••2b8e',
      model: 'Director Brain • Temp 0.4',
      note: 'Director Brain',
      extra: 'Balance: \$48.20 • Optical Flow 60fps • Fallback: GPT-4o Vision',
    ),
    ProviderEntry(
      name: 'OpenAI GPT-4o Vision',
      group: ProviderGroup.reasoning,
      status: AiStatus.connected,
      keyMasked: 'sk-••••••••••••77d1',
      model: 'Fallback LLM',
      note: 'Connected',
      extra: 'يُستدعى عند تجاوز المعدل',
    ),
    ProviderEntry(
      name: 'ElevenLabs Prime',
      group: ProviderGroup.audio,
      status: AiStatus.active,
      keyMasked: 'el_••••••••••••5c90',
      model: 'استنساخ صوتي عربي فائق',
      note: '120ms',
      extra: 'Latency: Low • Ultra Clones: Active',
    ),
    ProviderEntry(
      name: 'Suno / Udio Music Engine',
      group: ProviderGroup.audio,
      status: AiStatus.connected,
      keyMasked: 'su_••••••••••••a3f7',
      model: 'v3.5 Auto',
      note: '140 BPM',
      extra: 'Beat Grid Sync • Stem Split: On',
    ),
    ProviderEntry(
      name: 'ComfyUI (الجسر المحلي RTX 4090)',
      group: ProviderGroup.local,
      status: AiStatus.connected,
      keyMasked: 'ws://127.0.0.1:8188/ws/omnicut-stream',
      model: 'AnimateDiff_Lightning_v4.json',
      note: 'Local Rig Online',
      extra: 'VRAM: 4.8 / 24 GB (Cool 44°C) • Zero Cloud Cost',
    ),
  ];

  /// Spend distribution: (label, usd, percent).
  static const List<(String, double, int)> spendBreakdown = [
    ('Runway & Sora (Video)', 92.60, 65),
    ('Claude 3.5 & GPT-4o (Reasoning)', 28.50, 20),
    ('ElevenLabs & Suno (Audio)', 21.40, 15),
  ];

  static const List<(String, int)> latencyList = [
    ('Runway Gen-3 API (us-east)', 38),
    ('Anthropic Sonnet (Director)', 42),
    ('OpenAI Sora Gateway', 64),
    ('ElevenLabs Arabic Voices', 118),
    ('Local RTX 4090 (ComfyUI)', 1),
  ];

  static const List<String> routingModes = [
    'Cost Saver',
    'Max 4K Cinema',
    'Lowest Ping',
  ];

  static const List<(String, String)> autonomyOptions = [
    ('قص تلقائي بدون تأكيد', 'Auto-Cut Without Confirmation'),
    ('طلب موافقة للمخرج النصي', 'Require Prompt Cost Approval'),
    ('تسريع الكاش الإطاري المحلي', 'Local Frame Cache Acceleration'),
  ];

  // ── Onboarding ─────────────────────────────────────────────────────────
  static const List<(String, String)> gpuStats = [
    ('FP8 Tensor TFLOPS', '1,321'),
    ('Memory Clock', '21.2 Gbps'),
    ('Tensor Cores', 'Gen 4 • 512'),
  ];

  static const List<(String, String, String, bool)> canvasRatios = [
    ('9:16', 'ريلز / شورتس', 'Shorts & Reels', true),
    ('2.39:1', 'سينما سكوب', 'Scope Cinema', false),
    ('16:9', 'سينما UHD', 'Cinema UHD', false),
  ];

  /// Monthly cost cap from the provider-gateway settings mock.
  static const double monthlyCapUsd = 200;
  static const double spentUsd = 142.5;
  static const int activeEndpoints = 4;
  static const int totalEndpoints = 6;
  static const int latencyMs = 38;
}

class ProviderEntry {
  final String name;
  final ProviderGroup group;
  final AiStatus status;
  final String? keyMasked;
  final String model;
  final String note;
  final String extra;

  const ProviderEntry({
    required this.name,
    required this.group,
    required this.status,
    required this.keyMasked,
    required this.model,
    required this.note,
    this.extra = '',
  });
}

enum ProviderGroup { video, reasoning, audio, local }

class RecentProject {
  final String name;
  final String badge;
  final String meta;
  final String sizeGb;
  final String timecode;
  final String actionLabel;
  final List<Color> gradient;
  final bool vertical;

  const RecentProject({
    required this.name,
    required this.badge,
    required this.meta,
    required this.sizeGb,
    required this.timecode,
    required this.actionLabel,
    required this.gradient,
    this.vertical = false,
  });
}

class Pathway {
  final String title;
  final String subtitle;
  final IconData icon;
  final String action;
  final String tag;

  const Pathway({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.action,
    required this.tag,
  });
}

class QuickSuggestion {
  final String title;
  final String subtitle;
  final IconData icon;

  const QuickSuggestion({
    required this.title,
    required this.subtitle,
    required this.icon,
  });
}
