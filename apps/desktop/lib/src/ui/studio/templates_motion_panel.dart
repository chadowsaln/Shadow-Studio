import 'package:editing_core/editing_core.dart' hide Clip, TextAlign;
import 'package:flutter/material.dart';

import '../../controller/editor_controller.dart';
import '../../theme/shadow_colors.dart';
import '../../theme/shadow_typography.dart';

/// Studio panel offering full suite of video montage templates, motion graphics,
/// cinematic color grades, audio ducking, auto-cut silence, and AI rhythm auditing.
class TemplatesMotionPanel extends StatefulWidget {
  const TemplatesMotionPanel({
    super.key,
    required this.controller,
  });

  final EditorController controller;

  @override
  State<TemplatesMotionPanel> createState() => _TemplatesMotionPanelState();
}

class _TemplatesMotionPanelState extends State<TemplatesMotionPanel>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  // Search & Filtering
  String _searchQuery = '';
  TemplateCategory? _selectedCategory;

  // Motion Customization
  MotionElement _selectedMotionPreset = BuiltInMotionPresets.kineticHeadline();
  late TextEditingController _titleController;
  late TextEditingController _subtitleController;
  int _fontSizePx = 48;
  String _primaryColorHex = '#00E5FF';
  MotionAnimation _animationIn = MotionAnimation.popBounce;
  int _motionDurationSeconds = 4;

  // Montage Suite Controls
  double _silenceThresholdSec = 0.6;
  ColorGradePreset _selectedGrade = ColorGradePreset.tealAndOrange;
  final int _duckingLevelMb = -18000;
  final TextEditingController _transcriptController = TextEditingController();
  final int _wordsPerChunk = 4;
  CanvasAspectRatio _selectedAspectRatio = CanvasAspectRatio.landscape16x9;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _titleController = TextEditingController(text: _selectedMotionPreset.title);
    _subtitleController =
        TextEditingController(text: _selectedMotionPreset.subtitle ?? '');
  }

  @override
  void dispose() {
    _tabController.dispose();
    _titleController.dispose();
    _subtitleController.dispose();
    _transcriptController.dispose();
    super.dispose();
  }

  void _onMotionPresetSelected(MotionElement preset) {
    setState(() {
      _selectedMotionPreset = preset;
      _titleController.text = preset.title;
      _subtitleController.text = preset.subtitle ?? '';
      _fontSizePx = preset.fontSizePx;
      _primaryColorHex = preset.primaryColorHex;
      _animationIn = preset.animationIn;
      _motionDurationSeconds = (preset.durationTicks / 1000000).round();
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = ShadowColors.of(context);

    return Container(
      color: colors.surface0,
      child: Column(
        children: [
          // Sub-Tab Navigation Bar
          Container(
            height: 38,
            decoration: BoxDecoration(
              color: colors.surface1,
              border: Border(bottom: BorderSide(color: colors.border)),
            ),
            child: TabBar(
              controller: _tabController,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              indicatorColor: colors.accent,
              indicatorWeight: 2,
              labelColor: colors.accent,
              unselectedLabelColor: colors.textSecondary,
              labelStyle: ShadowTypography.caption
                  .copyWith(fontWeight: FontWeight.w600),
              tabs: const [
                Tab(icon: Icon(Icons.style, size: 16), text: 'Templates'),
                Tab(
                    icon: Icon(Icons.motion_photos_on, size: 16),
                    text: 'Motion'),
                Tab(icon: Icon(Icons.auto_fix_high, size: 16), text: 'Montage'),
                Tab(icon: Icon(Icons.analytics, size: 16), text: 'Audit & AI'),
              ],
            ),
          ),
          // Tab Content
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildTemplatesTab(colors),
                _buildMotionGraphicsTab(colors),
                _buildMontageSuiteTab(colors),
                _buildAiAuditTab(colors),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // TAB 1: TEMPLATES
  // ==========================================
  Widget _buildTemplatesTab(ShadowColors colors) {
    final templates = BuiltInTemplates.search(
      _searchQuery,
      category: _selectedCategory,
    );

    return Column(
      children: [
        // Search & Filter Header
        Padding(
          padding: const EdgeInsets.all(8.0),
          child: Column(
            children: [
              TextField(
                onChanged: (val) => setState(() => _searchQuery = val),
                style:
                    ShadowTypography.body.copyWith(color: colors.textPrimary),
                decoration: InputDecoration(
                  hintText: 'Search templates / ابحث عن قالب...',
                  hintStyle: ShadowTypography.caption
                      .copyWith(color: colors.textMuted),
                  prefixIcon:
                      Icon(Icons.search, size: 18, color: colors.textSecondary),
                  filled: true,
                  fillColor: colors.surface1,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(6),
                    borderSide: BorderSide(color: colors.border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(6),
                    borderSide: BorderSide(color: colors.border),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              // Category Filter Chips
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _filterChip('All / الكل', null, colors),
                    _filterChip('YouTube', TemplateCategory.youtube, colors),
                    _filterChip(
                        'Reels 9:16', TemplateCategory.socialReels, colors),
                    _filterChip(
                        'Cinematic', TemplateCategory.cinematic, colors),
                    _filterChip(
                        'Explainer', TemplateCategory.explainer, colors),
                    _filterChip('Podcast', TemplateCategory.podcast, colors),
                  ],
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        // Templates List
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.all(8.0),
            itemCount: templates.length,
            itemBuilder: (context, index) {
              final tmpl = templates[index];
              return _buildTemplateCard(tmpl, colors);
            },
          ),
        ),
      ],
    );
  }

  Widget _filterChip(String label, TemplateCategory? cat, ShadowColors colors) {
    final isSelected = _selectedCategory == cat;
    return Padding(
      padding: const EdgeInsets.only(right: 6.0),
      child: ChoiceChip(
        label: Text(label,
            style: ShadowTypography.caption.copyWith(
              color: isSelected ? colors.onAccent : colors.textSecondary,
            )),
        selected: isSelected,
        selectedColor: colors.accent,
        backgroundColor: colors.surface1,
        onSelected: (selected) {
          setState(() {
            _selectedCategory = selected ? cat : null;
          });
        },
      ),
    );
  }

  Widget _buildTemplateCard(TemplateDefinition tmpl, ShadowColors colors) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: colors.surface1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: colors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Banner with Aspect Ratio & Category Badges
          Container(
            height: 48,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  colors.accent.withValues(alpha: 0.7),
                  colors.surface2,
                ],
              ),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      tmpl.aspectRatio.label,
                      overflow: TextOverflow.ellipsis,
                      style: ShadowTypography.caption.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${(tmpl.defaultDurationTicks / 1000000).toStringAsFixed(0)}s',
                  style: ShadowTypography.numeric.copyWith(color: Colors.white),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tmpl.name,
                  style: ShadowTypography.title
                      .copyWith(color: colors.textPrimary),
                ),
                Text(
                  tmpl.nameAr,
                  style: ShadowTypography.caption.copyWith(
                    color: colors.accent,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  tmpl.descriptionAr,
                  style: ShadowTypography.caption
                      .copyWith(color: colors.textSecondary),
                ),
                const SizedBox(height: 10),
                // Actions
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          side: BorderSide(color: colors.border),
                          padding: const EdgeInsets.symmetric(vertical: 8),
                        ),
                        onPressed: () {
                          widget.controller.loadTemplateProject(tmpl);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                                content:
                                    Text('Loaded ${tmpl.name} as project')),
                          );
                        },
                        icon: const Icon(Icons.folder_open, size: 14),
                        label: const Text('Open / فتح',
                            style: ShadowTypography.caption),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: colors.accent,
                          foregroundColor: colors.onAccent,
                          padding: const EdgeInsets.symmetric(vertical: 8),
                        ),
                        onPressed: () async {
                          await widget.controller.applyTemplate(tmpl);
                          if (!mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                                content: Text('Applied ${tmpl.name} tracks')),
                          );
                        },
                        icon: const Icon(Icons.timeline, size: 14),
                        label: const Text('Apply / تطبيق',
                            style: ShadowTypography.caption),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // TAB 2: MOTION GRAPHICS
  // ==========================================
  Widget _buildMotionGraphicsTab(ShadowColors colors) {
    final presets = BuiltInMotionPresets.allPresets;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Presets / قوالب الموشن',
            style: ShadowTypography.title.copyWith(color: colors.textPrimary),
          ),
          const SizedBox(height: 8),
          // Presets Grid
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: presets.map((p) {
              final isSelected = _selectedMotionPreset.id == p.id;
              return InkWell(
                onTap: () => _onMotionPresetSelected(p),
                borderRadius: BorderRadius.circular(6),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? colors.accent.withValues(alpha: 0.2)
                        : colors.surface1,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: isSelected ? colors.accent : colors.border,
                      width: isSelected ? 1.5 : 1,
                    ),
                  ),
                  child: Text(
                    p.title,
                    style: ShadowTypography.caption.copyWith(
                      color: isSelected ? colors.accent : colors.textPrimary,
                      fontWeight:
                          isSelected ? FontWeight.bold : FontWeight.normal,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 16),
          const Divider(),
          const SizedBox(height: 8),

          // Live Preview Container
          Container(
            height: 90,
            decoration: BoxDecoration(
              color: Colors.black,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: colors.border),
            ),
            alignment: Alignment.center,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.75),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: _parseHexColor(_primaryColorHex),
                  width: 1.5,
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _titleController.text.isEmpty
                        ? 'Title Preview'
                        : _titleController.text,
                    style: ShadowTypography.title.copyWith(
                      color: _parseHexColor(_primaryColorHex),
                      fontSize: (_fontSizePx / 2.5).clamp(12, 24),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  if (_subtitleController.text.isNotEmpty)
                    Text(
                      _subtitleController.text,
                      style: ShadowTypography.caption
                          .copyWith(color: Colors.white70),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Customization Inputs
          TextField(
            controller: _titleController,
            onChanged: (val) => setState(() {}),
            style: ShadowTypography.body.copyWith(color: colors.textPrimary),
            decoration: InputDecoration(
              labelText: 'Title / النص الرئيسي',
              labelStyle: ShadowTypography.caption
                  .copyWith(color: colors.textSecondary),
              filled: true,
              fillColor: colors.surface1,
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _subtitleController,
            onChanged: (val) => setState(() {}),
            style: ShadowTypography.body.copyWith(color: colors.textPrimary),
            decoration: InputDecoration(
              labelText: 'Subtitle / النص الفرعي (اختياري)',
              labelStyle: ShadowTypography.caption
                  .copyWith(color: colors.textSecondary),
              filled: true,
              fillColor: colors.surface1,
            ),
          ),
          const SizedBox(height: 12),

          // Font Size Slider
          Row(
            children: [
              Text('Size: ${_fontSizePx}px', style: ShadowTypography.caption),
              Expanded(
                child: Slider(
                  value: _fontSizePx.toDouble(),
                  min: 24,
                  max: 80,
                  divisions: 28,
                  activeColor: colors.accent,
                  onChanged: (val) => setState(() => _fontSizePx = val.round()),
                ),
              ),
            ],
          ),

          // Color Palette Swatches
          Row(
            children: [
              const Text('Color: ', style: ShadowTypography.caption),
              const SizedBox(width: 8),
              ...[
                '#00E5FF', // Cyan
                '#FF0000', // Red
                '#FFD700', // Gold
                '#00E676', // Emerald
                '#9C27B0', // Purple
                '#FFFFFF', // White
              ].map((hex) => GestureDetector(
                    onTap: () => setState(() => _primaryColorHex = hex),
                    child: Container(
                      margin: const EdgeInsets.only(right: 6),
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: _parseHexColor(hex),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: _primaryColorHex == hex
                              ? Colors.white
                              : Colors.black45,
                          width: 2,
                        ),
                      ),
                    ),
                  )),
            ],
          ),
          const SizedBox(height: 16),

          // Insert Button
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: colors.accent,
              foregroundColor: colors.onAccent,
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
            onPressed: () async {
              final element = MotionElement(
                id: 'motion_${UuidV7.generate()}',
                type: _selectedMotionPreset.type,
                title: _titleController.text,
                subtitle: _subtitleController.text.isEmpty
                    ? null
                    : _subtitleController.text,
                fontSizePx: _fontSizePx,
                primaryColorHex: _primaryColorHex,
                animationIn: _animationIn,
                startTicks: widget.controller.playheadTicks,
                durationTicks: _motionDurationSeconds * 1000000,
              );
              await widget.controller.addMotionElement(element);
              if (!mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                    content:
                        Text('Inserted "${element.title}" onto overlay track')),
              );
            },
            icon: const Icon(Icons.add_circle, size: 16),
            label: Text(
              'Insert on Timeline (V2) / إدراج على التايملاين',
              style:
                  ShadowTypography.body.copyWith(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // TAB 3: MONTAGE SCIENCE SUITE
  // ==========================================
  Widget _buildMontageSuiteTab(ShadowColors colors) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Auto-Cut Silence
          _buildSuiteSection(
            title: '1. Auto-Cut Silence / تفريغ الصمت التلقائي',
            icon: Icons.content_cut,
            colors: colors,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Detects audio pauses and automatically creates tight jump cuts.',
                  style: ShadowTypography.caption
                      .copyWith(color: colors.textSecondary),
                ),
                Row(
                  children: [
                    Text(
                        'Min Pause: ${_silenceThresholdSec.toStringAsFixed(1)}s',
                        style: ShadowTypography.caption),
                    Expanded(
                      child: Slider(
                        value: _silenceThresholdSec,
                        min: 0.3,
                        max: 2.0,
                        divisions: 17,
                        activeColor: colors.accent,
                        onChanged: (val) =>
                            setState(() => _silenceThresholdSec = val),
                      ),
                    ),
                  ],
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: colors.surface2,
                    foregroundColor: colors.accent,
                  ),
                  onPressed: () async {
                    final applied = await widget.controller.autoCutSilence(
                      minSilenceTicks: (_silenceThresholdSec * 1000000).round(),
                    );
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(applied
                            ? 'Silence gaps cut successfully'
                            : 'No silence gaps found exceeding threshold'),
                      ),
                    );
                  },
                  icon: const Icon(Icons.auto_mode, size: 16),
                  label: const Text('Auto-Cut Silence & Ripple'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // 2. Cinematic Color Grading (LUTs)
          _buildSuiteSection(
            title: '2. Cinematic Color Grade (LUTs) / تصحيح وتلوين',
            icon: Icons.palette,
            colors: colors,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    ColorGradePreset.tealAndOrange,
                    ColorGradePreset.vintageFilm,
                    ColorGradePreset.cyberpunk,
                    ColorGradePreset.goldenHour,
                    ColorGradePreset.monochromeNoir,
                    ColorGradePreset.vibrantPop,
                  ].map((p) {
                    final isSel = _selectedGrade == p;
                    return InkWell(
                      onTap: () async {
                        setState(() => _selectedGrade = p);
                        await widget.controller.applyColorGrade(p);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 5),
                        decoration: BoxDecoration(
                          color: isSel ? colors.accent : colors.surface1,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(
                              color: isSel ? colors.accent : colors.border),
                        ),
                        child: Text(
                          '${p.labelEn} (${p.labelAr})',
                          style: ShadowTypography.caption.copyWith(
                            color: isSel ? colors.onAccent : colors.textPrimary,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // 3. Audio Ducking
          _buildSuiteSection(
            title: '3. Smart Audio Ducking / خفض الموسيقى الذكي',
            icon: Icons.volume_down,
            colors: colors,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Attenuates background soundtrack (-18dB) under spoken dialogue.',
                  style: ShadowTypography.caption
                      .copyWith(color: colors.textSecondary),
                ),
                const SizedBox(height: 6),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: colors.surface2,
                    foregroundColor: colors.accent,
                  ),
                  onPressed: () async {
                    await widget.controller
                        .applyAudioDucking(duckGainMb: _duckingLevelMb);
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                          content:
                              Text('Audio ducking applied to music tracks')),
                    );
                  },
                  icon: const Icon(Icons.music_note, size: 16),
                  label: const Text('Apply Ducking (-18dB)'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // 4. Synchronized Subtitles
          _buildSuiteSection(
            title: '4. Synced Subtitles / كابشن وترجمة متزامنة',
            icon: Icons.subtitles,
            colors: colors,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _transcriptController,
                  maxLines: 2,
                  style:
                      ShadowTypography.body.copyWith(color: colors.textPrimary),
                  decoration: InputDecoration(
                    hintText: 'Enter speech transcript / أدخل النص المنطوق...',
                    hintStyle: ShadowTypography.caption
                        .copyWith(color: colors.textMuted),
                    filled: true,
                    fillColor: colors.surface1,
                  ),
                ),
                const SizedBox(height: 6),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: colors.surface2,
                    foregroundColor: colors.accent,
                  ),
                  onPressed: () async {
                    if (_transcriptController.text.trim().isEmpty) return;
                    await widget.controller.generateSubtitles(
                      _transcriptController.text.trim(),
                      wordsPerChunk: _wordsPerChunk,
                    );
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                          content: Text('Generated timed subtitle overlays')),
                    );
                  },
                  icon: const Icon(Icons.translate, size: 16),
                  label: const Text('Generate Subtitle Track'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // 5. Canvas Re-framing
          _buildSuiteSection(
            title: '5. Reframe Aspect Ratio / إعادة تأطير الشاشة',
            icon: Icons.aspect_ratio,
            colors: colors,
            child: Row(
              children: [
                _aspectButton(
                    CanvasAspectRatio.landscape16x9, '16:9 YouTube', colors),
                const SizedBox(width: 6),
                _aspectButton(
                    CanvasAspectRatio.portrait9x16, '9:16 Reels', colors),
                const SizedBox(width: 6),
                _aspectButton(
                    CanvasAspectRatio.square1x1, '1:1 Square', colors),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _aspectButton(
      CanvasAspectRatio ratio, String label, ShadowColors colors) {
    final isSelected = _selectedAspectRatio == ratio;
    return Expanded(
      child: OutlinedButton(
        style: OutlinedButton.styleFrom(
          side: BorderSide(color: isSelected ? colors.accent : colors.border),
          backgroundColor: isSelected
              ? colors.accent.withValues(alpha: 0.15)
              : colors.surface1,
          padding: const EdgeInsets.symmetric(vertical: 6),
        ),
        onPressed: () async {
          setState(() => _selectedAspectRatio = ratio);
          await widget.controller.reframeCanvas(ratio);
        },
        child: Text(
          label,
          style: ShadowTypography.caption.copyWith(
            color: isSelected ? colors.accent : colors.textPrimary,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
          ),
        ),
      ),
    );
  }

  Widget _buildSuiteSection({
    required String title,
    required IconData icon,
    required ShadowColors colors,
    required Widget child,
  }) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colors.surface1,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: colors.accent),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  style: ShadowTypography.caption.copyWith(
                    fontWeight: FontWeight.bold,
                    color: colors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }

  // ==========================================
  // TAB 4: AI AUDIT & RECOMMENDATIONS
  // ==========================================
  Widget _buildAiAuditTab(ShadowColors colors) {
    final report = widget.controller.auditMontage();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Montage Health Score Card
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  colors.accent.withValues(alpha: 0.2),
                  colors.surface1,
                ],
              ),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: colors.accent.withValues(alpha: 0.5)),
            ),
            child: Row(
              children: [
                Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox(
                      width: 54,
                      height: 54,
                      child: CircularProgressIndicator(
                        value: report.pacingScore / 100.0,
                        backgroundColor: colors.surface2,
                        valueColor: AlwaysStoppedAnimation(colors.accent),
                        strokeWidth: 5,
                      ),
                    ),
                    Text(
                      '${report.pacingScore}',
                      style: ShadowTypography.title.copyWith(
                        color: colors.accent,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Pacing: ${report.pacingCategory}',
                        style: ShadowTypography.title
                            .copyWith(color: colors.textPrimary),
                      ),
                      Text(
                        'ASL (Average Shot Length): ${report.averageShotLengthSeconds.toStringAsFixed(1)}s',
                        style: ShadowTypography.caption
                            .copyWith(color: colors.textSecondary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Track Composition Breakdown
          Text('Timeline Composition / تشريح المسارات',
              style:
                  ShadowTypography.title.copyWith(color: colors.textPrimary)),
          const SizedBox(height: 8),
          Row(
            children: [
              _metricChip('Clips', '${report.totalClips}', colors),
              const SizedBox(width: 6),
              _metricChip('Video', '${report.videoTracksCount}', colors),
              const SizedBox(width: 6),
              _metricChip('Audio', '${report.audioTracksCount}', colors),
              const SizedBox(width: 6),
              _metricChip('Overlays', '${report.overlayTracksCount}', colors),
            ],
          ),
          const SizedBox(height: 16),

          // AI Actionable Recommendations
          Text('AI Recommendations / توصيات الذكاء الاصطناعي',
              style:
                  ShadowTypography.title.copyWith(color: colors.textPrimary)),
          const SizedBox(height: 8),

          if (report.recommendationsAr.isEmpty)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: colors.surface1,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Row(
                children: [
                  Icon(Icons.check_circle, color: colors.success, size: 18),
                  const SizedBox(width: 8),
                  Text(
                    'المشروع متوازن وممتاز وفق قواعد المونتاج الحديثة!',
                    style: ShadowTypography.caption
                        .copyWith(color: colors.success),
                  ),
                ],
              ),
            )
          else
            ...List.generate(report.recommendationsAr.length, (idx) {
              final ar = report.recommendationsAr[idx];
              final en = report.recommendationsEn[idx];
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: colors.surface1,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: colors.border),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.lightbulb_outline,
                        color: colors.warning, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(ar,
                              style: ShadowTypography.caption.copyWith(
                                color: colors.textPrimary,
                                fontWeight: FontWeight.w600,
                              )),
                          const SizedBox(height: 2),
                          Text(en,
                              style: ShadowTypography.caption.copyWith(
                                color: colors.textSecondary,
                                fontSize: 10,
                              )),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _metricChip(String label, String value, ShadowColors colors) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: colors.surface1,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: colors.border),
        ),
        child: Column(
          children: [
            Text(value,
                style: ShadowTypography.title.copyWith(color: colors.accent)),
            Text(label,
                style: ShadowTypography.caption
                    .copyWith(color: colors.textSecondary)),
          ],
        ),
      ),
    );
  }

  Color _parseHexColor(String hex) {
    try {
      final clean = hex.replaceAll('#', '');
      return Color(int.parse('FF$clean', radix: 16));
    } catch (_) {
      return Colors.white;
    }
  }
}
