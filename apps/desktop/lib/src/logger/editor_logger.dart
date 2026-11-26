import 'package:flutter/foundation.dart';

/// Severity level of a log event.
enum LogLevel {
  info,
  command,
  agent,
  warning,
  error,
}

/// Operational domain that produced the log event.
enum LogCategory {
  editor,
  agent,
  media,
  render,
  storage,
  system,
}

/// An immutable log record capturing an editor event, command, or diagnostic.
@immutable
class LogEntry {
  final int id;
  final DateTime timestamp;
  final LogLevel level;
  final LogCategory category;
  final String message;
  final String? details;

  const LogEntry({
    required this.id,
    required this.timestamp,
    required this.level,
    required this.category,
    required this.message,
    this.details,
  });

  String get timeFormatted {
    final h = timestamp.hour.toString().padLeft(2, '0');
    final m = timestamp.minute.toString().padLeft(2, '0');
    final s = timestamp.second.toString().padLeft(2, '0');
    final ms = timestamp.millisecond.toString().padLeft(3, '0');
    return '$h:$m:$s.$ms';
  }

  @override
  String toString() =>
      '[$timeFormatted] [${level.name.toUpperCase()}] [${category.name}] $message'
      '${details != null ? '\n  Details: $details' : ''}';
}

/// Central log manager providing real-time in-memory logging for Shadow Studio.
class EditorLogger extends ChangeNotifier {
  static final EditorLogger instance = EditorLogger();

  final int maxEntries;
  final List<LogEntry> _entries = [];
  int _nextId = 1;

  EditorLogger({this.maxEntries = 1000});

  List<LogEntry> get entries => List<LogEntry>.unmodifiable(_entries);

  int get errorCount => _entries.where((e) => e.level == LogLevel.error).length;

  int get warningCount =>
      _entries.where((e) => e.level == LogLevel.warning).length;

  void log({
    required LogLevel level,
    required LogCategory category,
    required String message,
    String? details,
  }) {
    final entry = LogEntry(
      id: _nextId++,
      timestamp: DateTime.now(),
      level: level,
      category: category,
      message: message,
      details: details,
    );

    _entries.add(entry);
    if (_entries.length > maxEntries) {
      _entries.removeRange(0, _entries.length - maxEntries);
    }
    notifyListeners();
  }

  void info(
    String message, {
    LogCategory category = LogCategory.editor,
    String? details,
  }) =>
      log(
        level: LogLevel.info,
        category: category,
        message: message,
        details: details,
      );

  void command(
    String message, {
    LogCategory category = LogCategory.editor,
    String? details,
  }) =>
      log(
        level: LogLevel.command,
        category: category,
        message: message,
        details: details,
      );

  void agent(
    String message, {
    String? details,
  }) =>
      log(
        level: LogLevel.agent,
        category: LogCategory.agent,
        message: message,
        details: details,
      );

  void warning(
    String message, {
    LogCategory category = LogCategory.editor,
    String? details,
  }) =>
      log(
        level: LogLevel.warning,
        category: category,
        message: message,
        details: details,
      );

  void error(
    String message, {
    LogCategory category = LogCategory.editor,
    String? details,
    Object? error,
  }) {
    final fullDetails = [
      if (details != null && details.isNotEmpty) details,
      if (error != null) 'Error: $error',
    ].join('\n');

    log(
      level: LogLevel.error,
      category: category,
      message: message,
      details: fullDetails.isNotEmpty ? fullDetails : null,
    );
  }

  void clear() {
    _entries.clear();
    notifyListeners();
  }

  String exportPlainText() {
    return _entries.map((e) => e.toString()).join('\n');
  }
}
