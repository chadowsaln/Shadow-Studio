import 'package:flutter/material.dart';

import '../../controller/editor_controller.dart';
import '../../theme/shadow_colors.dart';
import '../../theme/shadow_typography.dart';
import '../export/export_dialog.dart';
import '../media/media_bin_panel.dart';
import 'omnicut_style.dart';
import 'provider_hub_screen.dart';
import 'project_launcher_screen.dart';
import 'studio_screen_scaffold.dart';

enum StudioUtilityKind { ingest, assets, render }

/// Full-page Stitch S4/S6/S7 workspaces using the existing media and render
/// boundaries. No mock pipeline claims are made here: unavailable engines are
/// explicitly labelled as not connected.
class StudioUtilityScreen extends StatelessWidget {
  final StudioUtilityKind kind;
  final EditorController controller;

  const StudioUtilityScreen({
    super.key,
    required this.kind,
    required this.controller,
  });

  @override
  Widget build(BuildContext context) {
    final colors = ShadowColors.of(context);
    final title = switch (kind) {
      StudioUtilityKind.ingest => 'استيراد الوسائط',
      StudioUtilityKind.assets => 'مكتبة الأصول',
      StudioUtilityKind.render => 'التصدير والتسليم',
    };
    final subtitle = switch (kind) {
      StudioUtilityKind.ingest => 'SMART INGESTION • MEDIA WORKSPACE',
      StudioUtilityKind.assets => 'ASSET LIBRARY • PROJECT MEDIA',
      StudioUtilityKind.render => 'RENDER & DELIVER • EXPORT QUEUE',
    };

    return StudioScreenScaffold(
      title: title,
      subtitle: subtitle,
      onNavigate: (destination) => _navigate(context, destination),
      actions: [
        OmniMonoChip(
            text: kind == StudioUtilityKind.render
                ? 'EXPORT READY'
                : 'LOCAL WORKSPACE'),
      ],
      children: [
        StudioPanel(
          topAccent: true,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                OmniIconBox(
                  icon: switch (kind) {
                    StudioUtilityKind.ingest => Icons.file_download_outlined,
                    StudioUtilityKind.assets => Icons.video_library_outlined,
                    StudioUtilityKind.render => Icons.movie_creation_outlined,
                  },
                  color: colors.playhead,
                  size: 48,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          style: ShadowTypography.title.copyWith(
                              color: colors.textPrimary, fontSize: 20)),
                      const SizedBox(height: 4),
                      Text(_description,
                          style: ShadowTypography.body
                              .copyWith(color: colors.textSecondary)),
                    ],
                  ),
                ),
                if (kind == StudioUtilityKind.render)
                  OmniGradientButton(
                    label: 'إعداد التصدير',
                    icon: Icons.ios_share,
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (_) => ExportDialog(controller: controller),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        if (kind == StudioUtilityKind.ingest) _buildIngest(context, colors),
        if (kind == StudioUtilityKind.assets) _buildAssets(context, colors),
        if (kind == StudioUtilityKind.render) _buildRender(context, colors),
      ],
    );
  }

  String get _description => switch (kind) {
        StudioUtilityKind.ingest =>
          'أضف الملفات إلى المشروع وراجع الأصول المستوردة في مساحة واحدة.',
        StudioUtilityKind.assets =>
          'تصفّح وسائط المشروع وأضف المقاطع إلى خط الزمن.',
        StudioUtilityKind.render =>
          'راجع إعدادات التصدير وحالة المشروع قبل تجهيز نسخة التسليم.',
      };

  Widget _buildIngest(BuildContext context, ShadowColors colors) {
    final compact = MediaQuery.sizeOf(context).width < 900;
    if (compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _ingestSource(context, colors),
          const SizedBox(height: 14),
          _ingestPipeline(colors),
        ],
      );
    }
    return SizedBox(
      height: 580,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            flex: 3,
            child: _ingestSource(context, colors),
          ),
          const SizedBox(width: 14),
          Expanded(
            flex: 2,
            child: _ingestPipeline(colors),
          ),
        ],
      ),
    );
  }

  Widget _ingestSource(BuildContext context, ShadowColors colors) =>
      StudioPanel(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _SectionTitle(
                  title: 'مصدر الوسائط',
                  subtitle:
                      'أضف ملفات الفيديو والصوت والصور إلى مكتبة المشروع'),
              const SizedBox(height: 14),
              SizedBox(
                height: 260,
                child: Container(
                  decoration: BoxDecoration(
                    color: colors.surface0.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: colors.border),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.cloud_upload_outlined,
                          size: 56, color: colors.playhead),
                      const SizedBox(height: 14),
                      Text('أدخل الوسائط إلى مشروعك',
                          style: ShadowTypography.title.copyWith(
                              color: colors.textPrimary, fontSize: 17)),
                      const SizedBox(height: 6),
                      Text('استيراد الملفات متاح عبر لوحة Media Bin في المحرر.',
                          style: ShadowTypography.caption
                              .copyWith(color: colors.textSecondary)),
                      const SizedBox(height: 16),
                      OmniOutlineButton(
                        label: 'فتح المحرر',
                        icon: Icons.edit_outlined,
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              const Wrap(spacing: 8, runSpacing: 8, children: [
                OmniMonoChip(text: 'VIDEO • MP4 / MOV'),
                OmniMonoChip(text: 'AUDIO • WAV / AAC'),
                OmniMonoChip(text: 'IMAGE • PNG / JPG'),
              ]),
            ],
          ),
        ),
      );

  Widget _ingestPipeline(ShadowColors colors) => StudioPanel(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: SizedBox(
            height: 470,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _SectionTitle(
                    title: 'معالجة الوسائط', subtitle: 'حالة الأدوات المحلية'),
                const SizedBox(height: 10),
                const _PipelineRow(
                    label: 'فحص الملفات والبيانات',
                    status: 'جاهز',
                    ready: true),
                const _PipelineRow(
                    label: 'إنشاء Proxy', status: 'عند الاستيراد', ready: true),
                const _PipelineRow(
                    label: 'تحليل الصوت والموجة',
                    status: 'عند الاستيراد',
                    ready: true),
                const _PipelineRow(
                    label: 'تفريغ Whisper العربي',
                    status: 'غير موصول',
                    ready: false),
                const _PipelineRow(
                    label: 'فهرسة دلالية / تعرّف الوجوه',
                    status: 'غير متاح',
                    ready: false),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                      color: colors.warning.withValues(alpha: 0.08),
                      border: Border.all(
                          color: colors.warning.withValues(alpha: 0.3)),
                      borderRadius: BorderRadius.circular(8)),
                  child: Text(
                      'المراحل غير المتاحة معروضة بوضوح ولا تُنفّذ حتى توصيل محركها.',
                      style: ShadowTypography.caption
                          .copyWith(color: colors.textSecondary)),
                ),
              ],
            ),
          ),
        ),
      );

  Widget _buildAssets(BuildContext context, ShadowColors colors) {
    return SizedBox(
      height: 640,
      child: StudioPanel(
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: MediaBinPanel(controller: controller),
          ),
        ),
      ),
    );
  }

  Widget _buildRender(BuildContext context, ShadowColors colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(builder: (context, constraints) {
          final count = constraints.maxWidth > 850 ? 3 : 1;
          return GridView.count(
            crossAxisCount: count,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: count == 1 ? 4 : 2.4,
            children: [
              _RenderStat(
                  icon: Icons.movie_outlined,
                  title: 'التسلسل',
                  value: controller.document.name,
                  color: colors.playhead),
              _RenderStat(
                  icon: Icons.layers_outlined,
                  title: 'المسارات',
                  value: '${controller.document.tracks.length} مسار',
                  color: colors.aiTimeline),
              _RenderStat(
                  icon: Icons.save_outlined,
                  title: 'الحفظ',
                  value: controller.isSaving ? 'جارٍ الحفظ' : 'جاهز للتصدير',
                  color: colors.success),
            ],
          );
        }),
        const SizedBox(height: 14),
        StudioPanel(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _SectionTitle(
                    title: 'قائمة التسليم',
                    subtitle: 'اختر ملف تعريف ثم ابدأ تصدير المشروع'),
                const SizedBox(height: 12),
                const _PipelineRow(
                    label: 'YouTube 1080p • H.264',
                    status: 'ملف تعريف متاح',
                    ready: true),
                const _PipelineRow(
                    label: '4K Master • H.265 / ProRes',
                    status: 'ملف تعريف متاح',
                    ready: true),
                const _PipelineRow(
                    label: 'Web Review • 720p',
                    status: 'ملف تعريف متاح',
                    ready: true),
                const SizedBox(height: 12),
                Text(
                    'تظهر حالة إتمام فعلية داخل نافذة التصدير؛ قائمة التصدير المتعددة وScopes ليست موصولة بعد.',
                    style: ShadowTypography.caption
                        .copyWith(color: colors.textMuted)),
              ],
            ),
          ),
        ),
      ],
    );
  }

  void _navigate(BuildContext context, String destination) {
    switch (destination) {
      case 'editor':
        Navigator.of(context).popUntil((route) => route.isFirst);
        break;
      case 'ingest':
      case 'assets':
      case 'render':
        final next = switch (destination) {
          'assets' => StudioUtilityKind.assets,
          'render' => StudioUtilityKind.render,
          _ => StudioUtilityKind.ingest,
        };
        Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
            builder: (_) =>
                StudioUtilityScreen(kind: next, controller: controller)));
        break;
      case 'launcher':
        Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
            builder: (_) => ProjectLauncherScreen(controller: controller)));
        break;
      case 'providers':
        Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) =>
                ProviderHubScreen(onNavigate: (d) => _navigate(context, d))));
        break;
    }
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;
  final String subtitle;
  const _SectionTitle({required this.title, required this.subtitle});
  @override
  Widget build(BuildContext context) {
    final colors = ShadowColors.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title,
          style: ShadowTypography.title
              .copyWith(color: colors.textPrimary, fontSize: 15)),
      const SizedBox(height: 3),
      Text(subtitle,
          style:
              ShadowTypography.caption.copyWith(color: colors.textSecondary)),
    ]);
  }
}

class _PipelineRow extends StatelessWidget {
  final String label;
  final String status;
  final bool ready;
  const _PipelineRow(
      {required this.label, required this.status, required this.ready});
  @override
  Widget build(BuildContext context) {
    final colors = ShadowColors.of(context);
    final tint = ready ? colors.success : colors.warning;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 11),
      decoration: BoxDecoration(
          border: Border(
              bottom: BorderSide(color: colors.border.withValues(alpha: 0.6)))),
      child: Row(children: [
        Icon(ready ? Icons.check_circle_outline : Icons.hourglass_empty,
            size: 16, color: tint),
        const SizedBox(width: 8),
        Expanded(
            child: Text(label,
                style: ShadowTypography.body
                    .copyWith(color: colors.textPrimary, fontSize: 12))),
        Text(status,
            style:
                ShadowTypography.caption.copyWith(color: tint, fontSize: 10)),
      ]),
    );
  }
}

class _RenderStat extends StatelessWidget {
  final IconData icon;
  final String title;
  final String value;
  final Color color;
  const _RenderStat(
      {required this.icon,
      required this.title,
      required this.value,
      required this.color});
  @override
  Widget build(BuildContext context) {
    final colors = ShadowColors.of(context);
    return StudioPanel(
        child: Padding(
      padding: const EdgeInsets.all(14),
      child: Row(children: [
        OmniIconBox(icon: icon, color: color, size: 42),
        const SizedBox(width: 12),
        Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
              Text(title,
                  style: ShadowTypography.caption
                      .copyWith(color: colors.textSecondary)),
              const SizedBox(height: 4),
              Text(value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ShadowTypography.body.copyWith(
                      color: colors.textPrimary, fontWeight: FontWeight.w700)),
            ])),
      ]),
    ));
  }
}
