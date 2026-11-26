import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../logger/editor_logger.dart';
import 'package:shadow_agent_runtime/agent_runtime.dart';
import '../../theme/shadow_colors.dart';
import '../../theme/shadow_typography.dart';

/// Interactive Logs & Diagnostics panel for Shadow Studio.
class LogsPanel extends StatefulWidget {
  final EditorLogger? logger;

  const LogsPanel({super.key, this.logger});

  @override
  State<LogsPanel> createState() => _LogsPanelState();
}

enum _LogFilter {
  all,
  commands,
  ai,
  warnings,
  errors,
}

class _LogsPanelState extends State<LogsPanel> {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  _LogFilter _activeFilter = _LogFilter.all;
  bool _autoScroll = true;
  String _searchQuery = '';
  final Set<int> _expandedEntries = {};

  EditorLogger get _logger => widget.logger ?? EditorLogger.instance;

  @override
  void initState() {
    super.initState();
    _logger.addListener(_onLoggerUpdated);
  }

  @override
  void dispose() {
    _logger.removeListener(_onLoggerUpdated);
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onLoggerUpdated() {
    if (!mounted) return;
    setState(() {});
    if (_autoScroll && _scrollController.hasClients) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollController.hasClients) {
          _scrollController.animateTo(
            _scrollController.position.maxScrollExtent,
            duration: const Duration(milliseconds: 150),
            curve: Curves.easeOut,
          );
        }
      });
    }
  }

  List<LogEntry> _filterEntries(List<LogEntry> entries) {
    return entries.where((entry) {
      // 1. Filter by category/level
      final matchesFilter = switch (_activeFilter) {
        _LogFilter.all => true,
        _LogFilter.commands => entry.level == LogLevel.command,
        _LogFilter.ai =>
          entry.category == LogCategory.agent || entry.level == LogLevel.agent,
        _LogFilter.warnings => entry.level == LogLevel.warning,
        _LogFilter.errors => entry.level == LogLevel.error,
      };
      if (!matchesFilter) return false;

      // 2. Filter by search query
      if (_searchQuery.isNotEmpty) {
        final query = _searchQuery.toLowerCase();
        final inMessage = entry.message.toLowerCase().contains(query);
        final inDetails = entry.details?.toLowerCase().contains(query) ?? false;
        final inCategory = entry.category.name.toLowerCase().contains(query);
        if (!inMessage && !inDetails && !inCategory) return false;
      }

      return true;
    }).toList();
  }

  void _copyAllLogs() {
    final text = _logger.exportPlainText();
    if (text.isEmpty) return;
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Logs copied to clipboard'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  void _showDiagnosticsDialog() {
    final colors = ShadowColors.of(context);
    final records = _logger.entries
        .map(
          (e) => DiagnosticLogRecord(
            timestamp: e.timestamp,
            level: e.level.name,
            category: e.category.name,
            message: e.message,
            details: e.details,
          ),
        )
        .toList();

    final report = const LogDiagnosticEngine().analyzeRecords(records);

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: colors.surface1,
        title: Row(
          children: [
            Icon(
              report.hasErrors
                  ? Icons.error_outline
                  : (report.hasIssues
                      ? Icons.warning_amber
                      : Icons.check_circle_outline),
              color: report.hasErrors
                  ? colors.danger
                  : (report.hasIssues ? colors.warning : colors.success),
              size: 20,
            ),
            const SizedBox(width: 8),
            Text(
              'تشخيص السجلات وإصلاح المشاكل (Diagnostics)',
              style: ShadowTypography.title.copyWith(
                color: colors.textPrimary,
                fontSize: 14,
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 520,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colors.surface0,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: colors.border),
                ),
                child: Text(
                  '${report.summaryAr}\n${report.summary}',
                  style: ShadowTypography.caption.copyWith(
                    color: colors.textSecondary,
                    height: 1.4,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              if (!report.hasIssues)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.verified, color: colors.success, size: 24),
                      const SizedBox(width: 8),
                      Text(
                        'لا توجد أخطاء في استجابات النماذج أو بيئة التحرير.',
                        style: ShadowTypography.body.copyWith(
                          color: colors.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                )
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: report.issues.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (ctx, i) {
                      final issue = report.issues[i];
                      return Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: colors.surface2,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: issue.severity == DiagnosticSeverity.error ||
                                    issue.severity ==
                                        DiagnosticSeverity.critical
                                ? colors.danger
                                : colors.warning,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  '[${issue.code}]',
                                  style: ShadowTypography.caption.copyWith(
                                    color: colors.accent,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    issue.titleAr,
                                    style: ShadowTypography.caption.copyWith(
                                      color: colors.textPrimary,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              issue.descriptionAr,
                              style: ShadowTypography.caption.copyWith(
                                color: colors.textSecondary,
                                fontSize: 11,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: colors.surface0,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(Icons.build,
                                      size: 12, color: colors.accent),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      'الحل المقترح: ${issue.recommendedFixAr}',
                                      style: ShadowTypography.caption.copyWith(
                                        color: colors.textPrimary,
                                        fontSize: 10.5,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('إغلاق'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = ShadowColors.of(context);
    final filtered = _filterEntries(_logger.entries);

    return Container(
      color: colors.surface0,
      child: Column(
        children: [
          // Header / Toolbar
          _buildToolbar(colors),
          Container(height: 1, color: colors.border),

          // Search and Filters Bar
          _buildFiltersBar(colors),
          Container(height: 1, color: colors.border),

          // Log Entries List
          Expanded(
            child: filtered.isEmpty
                ? _buildEmptyState(colors)
                : ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    itemCount: filtered.length,
                    itemBuilder: (context, index) {
                      final entry = filtered[index];
                      final isExpanded = _expandedEntries.contains(entry.id);
                      return _buildLogCard(entry, isExpanded, colors);
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildToolbar(ShadowColors colors) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      color: colors.surface1,
      child: Row(
        children: [
          Icon(Icons.terminal, size: 16, color: colors.accent),
          const SizedBox(width: 8),
          Text(
            'Console Log',
            style: ShadowTypography.caption.copyWith(
              color: colors.textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: colors.surface2,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              '${_logger.entries.length}',
              style: ShadowTypography.caption.copyWith(
                color: colors.textSecondary,
                fontSize: 10,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const Spacer(),

          // Diagnose & Fix button
          IconButton(
            key: const ValueKey('diagnose_and_fix_button'),
            icon: const Icon(Icons.auto_fix_high, size: 16),
            color: colors.accent,
            tooltip: 'تشخيص وإصلاح الأخطاء (Diagnose & Fix)',
            onPressed: _showDiagnosticsDialog,
          ),

          // Auto-scroll toggle
          IconButton(
            icon: Icon(
              Icons.vertical_align_bottom,
              size: 16,
              color: _autoScroll ? colors.accent : colors.textMuted,
            ),
            tooltip: _autoScroll ? 'Auto-scroll ON' : 'Auto-scroll OFF',
            onPressed: () => setState(() => _autoScroll = !_autoScroll),
          ),

          // Copy button
          IconButton(
            icon: const Icon(Icons.copy, size: 15),
            color: colors.textSecondary,
            tooltip: 'Copy all logs',
            onPressed: _logger.entries.isEmpty ? null : _copyAllLogs,
          ),

          // Clear button
          IconButton(
            icon: const Icon(Icons.delete_sweep, size: 16),
            color: colors.danger,
            tooltip: 'Clear logs',
            onPressed: _logger.entries.isEmpty
                ? null
                : () {
                    _logger.clear();
                    setState(() => _expandedEntries.clear());
                  },
          ),
        ],
      ),
    );
  }

  Widget _buildFiltersBar(ShadowColors colors) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      color: colors.surface1.withValues(alpha: 0.6),
      child: Column(
        children: [
          // Search input
          SizedBox(
            height: 30,
            child: TextField(
              controller: _searchController,
              onChanged: (val) => setState(() => _searchQuery = val.trim()),
              style: ShadowTypography.caption.copyWith(
                color: colors.textPrimary,
                fontSize: 11,
              ),
              decoration: InputDecoration(
                hintText: 'Filter logs…',
                hintStyle: ShadowTypography.caption.copyWith(
                  color: colors.textMuted,
                  fontSize: 11,
                ),
                prefixIcon:
                    Icon(Icons.search, size: 14, color: colors.textMuted),
                prefixIconConstraints:
                    const BoxConstraints(minWidth: 26, minHeight: 26),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, size: 12),
                        padding: EdgeInsets.zero,
                        color: colors.textMuted,
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                        },
                      )
                    : null,
                contentPadding: const EdgeInsets.symmetric(vertical: 0),
                filled: true,
                fillColor: colors.surface2,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(4),
                  borderSide: BorderSide(color: colors.border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(4),
                  borderSide: BorderSide(color: colors.border),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),

          // Filter chips
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildFilterChip('All', _LogFilter.all, colors),
                const SizedBox(width: 4),
                _buildFilterChip('Commands', _LogFilter.commands, colors),
                const SizedBox(width: 4),
                _buildFilterChip('AI', _LogFilter.ai, colors),
                const SizedBox(width: 4),
                _buildFilterChip('Warnings', _LogFilter.warnings, colors),
                const SizedBox(width: 4),
                _buildFilterChip('Errors', _LogFilter.errors, colors),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(
    String label,
    _LogFilter filter,
    ShadowColors colors,
  ) {
    final isSelected = _activeFilter == filter;
    return InkWell(
      onTap: () => setState(() => _activeFilter = filter),
      borderRadius: BorderRadius.circular(3),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: isSelected
              ? colors.accent.withValues(alpha: 0.2)
              : colors.surface2,
          borderRadius: BorderRadius.circular(3),
          border: Border.all(
            color: isSelected ? colors.accent : colors.border,
            width: 1,
          ),
        ),
        child: Text(
          label,
          style: ShadowTypography.caption.copyWith(
            color: isSelected ? colors.accent : colors.textSecondary,
            fontSize: 10,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }

  Widget _buildLogCard(
    LogEntry entry,
    bool isExpanded,
    ShadowColors colors,
  ) {
    final levelColor = switch (entry.level) {
      LogLevel.error => colors.danger,
      LogLevel.warning => colors.warning,
      LogLevel.agent => colors.accent,
      LogLevel.command => colors.selection,
      LogLevel.info => colors.textSecondary,
    };

    final hasDetails = entry.details != null && entry.details!.isNotEmpty;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: InkWell(
        onTap: hasDetails
            ? () {
                setState(() {
                  if (isExpanded) {
                    _expandedEntries.remove(entry.id);
                  } else {
                    _expandedEntries.add(entry.id);
                  }
                });
              }
            : null,
        borderRadius: BorderRadius.circular(4),
        child: Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: colors.surface1.withValues(alpha: 0.7),
            borderRadius: BorderRadius.circular(4),
            border: Border.all(
              color: entry.level == LogLevel.error
                  ? colors.danger.withValues(alpha: 0.5)
                  : colors.border.withValues(alpha: 0.5),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top line: time + badge + category
              Row(
                children: [
                  Text(
                    entry.timeFormatted,
                    style: ShadowTypography.numeric.copyWith(
                      color: colors.textMuted,
                      fontSize: 9,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: levelColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(2),
                    ),
                    child: Text(
                      entry.level.name.toUpperCase(),
                      style: ShadowTypography.caption.copyWith(
                        color: levelColor,
                        fontSize: 8,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '[${entry.category.name}]',
                    style: ShadowTypography.caption.copyWith(
                      color: colors.textMuted,
                      fontSize: 9,
                    ),
                  ),
                  const Spacer(),
                  if (hasDetails)
                    Icon(
                      isExpanded
                          ? Icons.keyboard_arrow_up
                          : Icons.keyboard_arrow_down,
                      size: 14,
                      color: colors.textMuted,
                    ),
                ],
              ),
              const SizedBox(height: 3),

              // Message
              Text(
                entry.message,
                style: ShadowTypography.caption.copyWith(
                  color: entry.level == LogLevel.error
                      ? colors.danger
                      : colors.textPrimary,
                  fontSize: 11,
                  height: 1.25,
                ),
              ),

              // Expanded details
              if (isExpanded && hasDetails) ...[
                const SizedBox(height: 6),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: colors.surface0,
                    borderRadius: BorderRadius.circular(3),
                    border: Border.all(color: colors.border),
                  ),
                  child: SelectableText(
                    entry.details!,
                    style: ShadowTypography.numeric.copyWith(
                      color: colors.textSecondary,
                      fontSize: 9,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState(ShadowColors colors) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.notes_outlined, size: 36, color: colors.textMuted),
          const SizedBox(height: 8),
          Text(
            _searchQuery.isNotEmpty
                ? 'No matching logs found'
                : 'No logs recorded yet',
            style: ShadowTypography.caption.copyWith(
              color: colors.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}
