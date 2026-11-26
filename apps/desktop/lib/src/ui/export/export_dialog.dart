import 'dart:async';

import 'package:editing_core/editing_core.dart';
import 'package:flutter/material.dart';
import 'package:render_pipeline/render_pipeline.dart';
import 'package:file_picker/file_picker.dart';

import '../../controller/editor_controller.dart';
import '../../logger/editor_logger.dart';
import '../../theme/shadow_colors.dart';
import '../../theme/shadow_typography.dart';
import '../../utils/timecode_formatter.dart';

/// Export dialog conforming to MVP UI/UX Design Spec S3.
class ExportDialog extends StatefulWidget {
  final EditorController controller;

  const ExportDialog({super.key, required this.controller});

  @override
  State<ExportDialog> createState() => _ExportDialogState();
}

class _ExportDialogState extends State<ExportDialog> {
  String _selectedPreset = 'mp4-h264-1080p';
  bool _isRendering = false;
  double _renderProgress = 0.0;
  String? _errorMessage;
  bool _isCompleted = false;
  String? _outputPath;
  bool _customSizeSelected = false;
  RenderQueue? _activeQueue;
  String? _activeJobId;

  final Map<String, RenderPreset> _presets = RenderPreset.builtins;

  Future<void> _startExport() async {
    final preset = _presets[_selectedPreset]!;
    if (preset.hasVideo && widget.controller.document.assets.isEmpty) {
      setState(() => _errorMessage =
          'Add at least one video or image to the timeline before exporting a video file.');
      return;
    }
    final pick = await FilePicker.platform.saveFile(
      dialogTitle: 'Save rendered output',
      fileName: 'shadow_export.${_extensionFor(preset)}',
      type: FileType.custom,
      allowedExtensions: [_extensionFor(preset)],
    );
    if (pick == null || pick.isEmpty || !mounted) return;
    setState(() {
      _isRendering = true;
      _renderProgress = 0.0;
      _errorMessage = null;
      _isCompleted = false;
      _outputPath = pick;
    });

    try {
      // 1. Pre-flight validation via resolveGraph
      final totalTicks = widget.controller.totalDurationTicks;
      final graphJson = widget.controller.editingService.resolveGraph(
        revision: widget.controller.revision,
        range: RangeTicks(startTicks: 0, durationTicks: totalTicks),
      );
      final graph = RenderGraphDoc.parse(graphJson.toJson());
      final queue = RenderQueue(backend: ProcessRenderBackend());
      _activeQueue = queue;
      widget.controller.logger.info(
        'Export started: Preset "${preset.id}" -> $pick',
        category: LogCategory.render,
      );
      final job = queue.enqueue(
        graph,
        preset: preset,
        outputUri: pick,
      );
      _activeJobId = job.id;
      final subscription = queue.changes.listen((jobs) {
        final current = jobs.where((item) => item.id == job.id).firstOrNull;
        if (current == null || !mounted) return;
        setState(() {
          _renderProgress = current.progress;
          _isRendering = current.state == RenderJobState.running ||
              current.state == RenderJobState.queued;
          _isCompleted = current.state == RenderJobState.succeeded;
          _errorMessage =
              current.state == RenderJobState.failed ? current.error : null;
          if (current.state == RenderJobState.cancelled) {
            _errorMessage = 'Export cancelled.';
          }
        });
      });
      await queue.drain();
      await subscription.cancel();
      if (!mounted) return;
      final result = queue.jobById(job.id);
      setState(() {
        _isRendering = false;
        _isCompleted = result?.state == RenderJobState.succeeded;
        _renderProgress = _isCompleted ? 1 : 0;
        _errorMessage =
            result?.state == RenderJobState.failed ? result?.error : null;
        if (result?.state == RenderJobState.cancelled) {
          _errorMessage = 'Export cancelled.';
        }
      });
      if (_isCompleted) {
        widget.controller.logger.info(
          'Export succeeded: $pick',
          category: LogCategory.render,
        );
      } else if (result?.state == RenderJobState.failed) {
        widget.controller.logger.error(
          'Export failed: ${result?.error}',
          category: LogCategory.render,
        );
      } else if (result?.state == RenderJobState.cancelled) {
        widget.controller.logger.warning(
          'Export cancelled by user',
          category: LogCategory.render,
        );
      }
    } catch (e) {
      widget.controller.logger.error(
        'Export did not start: $e',
        category: LogCategory.render,
        error: e,
      );
      setState(() {
        _isRendering = false;
        _errorMessage = 'Export did not start: $e';
      });
    }
  }

  void _cancelExport() {
    final jobId = _activeJobId;
    if (jobId != null) {
      _activeQueue?.cancel(jobId);
    }
    setState(() {
      _isRendering = false;
    });
  }

  @override
  void dispose() {
    final jobId = _activeJobId;
    if (_isRendering && jobId != null) _activeQueue?.cancel(jobId);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = ShadowColors.of(context);
    final totalTicks = widget.controller.totalDurationTicks;

    return Dialog(
      backgroundColor: colors.surface1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: colors.border),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header
              Row(
                children: [
                  Icon(Icons.video_settings, color: colors.accent, size: 24),
                  const SizedBox(width: 12),
                  Text('Export Sequence',
                      style: ShadowTypography.display
                          .copyWith(color: colors.textPrimary, fontSize: 18)),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.close, size: 18),
                    color: colors.textSecondary,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Summary
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colors.surface0,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: colors.border),
                ),
                child: Wrap(
                  spacing: 24,
                  runSpacing: 8,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Total Duration',
                            style: ShadowTypography.caption
                                .copyWith(color: colors.textSecondary)),
                        Text(TimecodeFormatter.format(totalTicks),
                            style: ShadowTypography.numeric.copyWith(
                                color: colors.textPrimary, fontSize: 14)),
                      ],
                    ),
                    const SizedBox(width: 24),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Sequence Profile',
                            style: ShadowTypography.caption
                                .copyWith(color: colors.textSecondary)),
                        Text(
                            '${widget.controller.document.profile.width}x${widget.controller.document.profile.height} @ ${widget.controller.document.timebase.fpsNum}/${widget.controller.document.timebase.fpsDen} fps',
                            style: ShadowTypography.numeric.copyWith(
                                color: colors.textPrimary, fontSize: 14)),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Preset Selector
              Text('EXPORT PRESET',
                  style: ShadowTypography.caption.copyWith(
                      color: colors.textSecondary,
                      fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: colors.surface0,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: colors.border),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: _selectedPreset,
                    isExpanded: true,
                    dropdownColor: colors.surface1,
                    items: _presets.entries.map((e) {
                      return DropdownMenuItem<String>(
                        value: e.key,
                        child: Text(e.value.label,
                            style: ShadowTypography.body.copyWith(
                                color: colors.textPrimary, fontSize: 12)),
                      );
                    }).toList(),
                    onChanged: _isRendering
                        ? null
                        : (val) {
                            if (val != null) {
                              setState(() => _selectedPreset = val);
                            }
                          },
                  ),
                ),
              ),
              const SizedBox(height: 20),

              if (_outputPath != null)
                Text(
                  'Output: $_outputPath',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: ShadowTypography.caption
                      .copyWith(color: colors.textSecondary),
                ),
              const SizedBox(height: 8),
              if (presetForCurrent.hasVideo)
                Row(
                  children: [
                    Expanded(
                        child: Text('Output size',
                            style: ShadowTypography.caption
                                .copyWith(color: colors.textSecondary))),
                    DropdownButton<String>(
                      value: _customSizeSelected
                          ? 'Custom'
                          : '${_presets[_selectedPreset]!.width ?? widget.controller.document.profile.width}x${_presets[_selectedPreset]!.height ?? widget.controller.document.profile.height}',
                      items: _sizesFor(_presets[_selectedPreset]!)
                          .map((size) =>
                              DropdownMenuItem(value: size, child: Text(size)))
                          .toList(),
                      onChanged: _isRendering
                          ? null
                          : (size) {
                              if (size == null) return;
                              if (size == 'Custom') {
                                _showCustomSizeDialog();
                                return;
                              }
                              final parts = size.split('x');
                              final base = _presets[_selectedPreset]!;
                              final custom = RenderPreset.custom(
                                id: '${base.id}-${size.replaceAll('x', '-')}',
                                label: '${base.label} $size',
                                base: base,
                                width: int.parse(parts[0]),
                                height: int.parse(parts[1]),
                              );
                              setState(() {
                                _presets[custom.id] = custom;
                                _selectedPreset = custom.id;
                                _customSizeSelected = false;
                              });
                            },
                    ),
                  ],
                ),
              if (_presets[_selectedPreset]!.pixelFormat.contains('a') ||
                  _presets[_selectedPreset]!.pixelFormat.contains('rgb') ||
                  _presets[_selectedPreset]!.pixelFormat.contains('4444'))
                const ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.check_circle_outline),
                  title: Text('Alpha channel enabled by selected codec'),
                ),

              // Progress Bar if rendering
              if (_isRendering || _isCompleted) ...[
                Row(
                  children: [
                    Text(
                      _isCompleted
                          ? 'Export Succeeded ✓'
                          : 'Rendering Plan (${(_renderProgress * 100).round()}%)',
                      style: ShadowTypography.body.copyWith(
                        color:
                            _isCompleted ? colors.success : colors.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    if (_isRendering)
                      TextButton(
                        onPressed: _cancelExport,
                        child: Text('Cancel',
                            style: TextStyle(color: colors.danger)),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                LinearProgressIndicator(
                  value: _renderProgress,
                  backgroundColor: colors.surface2,
                  valueColor: AlwaysStoppedAnimation(colors.accent),
                  minHeight: 6,
                  borderRadius: BorderRadius.circular(3),
                ),
                const SizedBox(height: 20),
              ],

              // Error banner if any
              if (_errorMessage != null) ...[
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: colors.danger.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: colors.danger),
                  ),
                  child: Text(_errorMessage!,
                      style: ShadowTypography.caption
                          .copyWith(color: colors.danger)),
                ),
                const SizedBox(height: 16),
              ],

              // Actions
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    onPressed:
                        _isRendering ? null : () => Navigator.of(context).pop(),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: colors.textSecondary,
                      side: BorderSide(color: colors.border),
                    ),
                    child: const Text('Close'),
                  ),
                  const SizedBox(width: 12),
                  FilledButton(
                    onPressed: _isRendering ? null : _startExport,
                    style: FilledButton.styleFrom(
                      backgroundColor: colors.accent,
                      foregroundColor: colors.onAccent,
                    ),
                    child: Text(_isCompleted ? 'Render Again' : 'Start Render'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  RenderPreset get presetForCurrent => _presets[_selectedPreset]!;

  List<String> _sizesFor(RenderPreset preset) {
    final currentW = preset.width ?? widget.controller.document.profile.width;
    final currentH = preset.height ?? widget.controller.document.profile.height;
    final standard = preset.container == RenderContainer.gif
        ? <String>['320x180', '480x270', '640x360']
        : <String>[
            '640x360',
            '854x480',
            '1280x720',
            '1920x1080',
            '2560x1440',
            '3840x2160',
            '${widget.controller.document.profile.width}x${widget.controller.document.profile.height}',
            '${currentW}x$currentH',
          ];
    return <String>{
      ...standard,
      'Custom',
    }.toList();
  }

  Future<void> _showCustomSizeDialog() async {
    final widthController = TextEditingController();
    final heightController = TextEditingController();
    final size = await showDialog<(int, int)>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Custom output size'),
        content: Row(children: [
          Expanded(
              child: TextField(
                  controller: widthController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Width'))),
          const SizedBox(width: 12),
          Expanded(
              child: TextField(
                  controller: heightController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Height'))),
        ]),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              final width = int.tryParse(widthController.text);
              final height = int.tryParse(heightController.text);
              if (width == null ||
                  height == null ||
                  width < 2 ||
                  height < 2 ||
                  width.isOdd ||
                  height.isOdd) {
                return;
              }
              Navigator.pop(context, (width, height));
            },
            child: const Text('Apply'),
          ),
        ],
      ),
    );
    widthController.dispose();
    heightController.dispose();
    if (size == null || !mounted) return;
    final base = _presets[_selectedPreset]!;
    final custom = RenderPreset.custom(
      id: '${base.id}-custom-${size.$1}x${size.$2}',
      label: '${base.label} (${size.$1}x${size.$2})',
      base: base,
      width: size.$1,
      height: size.$2,
    );
    setState(() {
      _presets[custom.id] = custom;
      _selectedPreset = custom.id;
      _customSizeSelected = true;
    });
  }

  String _extensionFor(RenderPreset preset) =>
      preset.id.startsWith('mov-') ? 'mov' : preset.container.fileExtension;
}
