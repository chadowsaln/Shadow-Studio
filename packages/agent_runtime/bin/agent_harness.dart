// ignore_for_file: depend_on_referenced_packages

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:editing_core/editing_core.dart' as core;
import 'package:shadow_agent_runtime/agent_runtime.dart';
import 'package:shadow_contracts/shadow_contracts.dart';
import 'package:shadow_permissions/permissions.dart' as permissions;
import 'package:shadow_provider_gateway/provider_gateway.dart';
import 'package:shadow_tool_system/tool_system.dart';

void main(List<String> args) async {
  final harness = AgentHarness();

  if (args.isEmpty || args.contains('--help') || args.contains('-h')) {
    harness.printUsage();
    return;
  }

  String? diagnosePath;
  String scenario = 'assemble_30s_ad';

  for (final arg in args) {
    if (arg.startsWith('--diagnose=')) {
      diagnosePath = arg.substring('--diagnose='.length);
    } else if (arg.startsWith('--scenario=')) {
      scenario = arg.substring('--scenario='.length);
    }
  }

  if (diagnosePath != null) {
    await harness.runDiagnosticsOnFile(diagnosePath);
    return;
  }

  await harness.runScenario(scenario);
}

class _HarnessApprovalGate implements ApprovalGate {
  _HarnessApprovalGate(this._manager, {required this.workspaceRoot});

  final permissions.PermissionManager _manager;
  final String workspaceRoot;

  @override
  Future<ApprovalToken?> requestApproval({
    required String taskId,
    required String callId,
    required AgentTool tool,
    required Map<String, Object?> arguments,
  }) async {
    final request = _manager.requestApproval(
      toolName: tool.name,
      riskLevel: tool.riskLevel,
      arguments: arguments,
      workspaceRoot: workspaceRoot,
    );
    return _manager.approve(request.requestId);
  }
}

class _HarnessToolAdapter implements ToolCallExecutor {
  _HarnessToolAdapter(this._executor, this._registry);

  final ToolExecutor _executor;
  final ToolRegistry _registry;

  @override
  AgentTool? resolve(String name) => _registry.resolve(name);

  @override
  Future<ToolResult> execute({
    required AIToolCall call,
    required ToolContext context,
    required AgentTool tool,
  }) async {
    final outcome = await _executor.executeCall(
      toolName: call.name,
      arguments: call.arguments,
      context: context,
    );
    return outcome.result;
  }
}

class AgentHarness {
  final LogDiagnosticEngine diagnosticEngine = const LogDiagnosticEngine();

  void printUsage() {
    stdout.writeln('''
================================================================================
                    SHADOW STUDIO — AGENT HARNESS & DIAGNOSTICS
================================================================================
Usage:
  dart run packages/agent_runtime/bin/agent_harness.dart [options]

Options:
  --scenario=<name>    Run automated model evaluation scenario.
                       Supported scenarios:
                         - assemble_30s_ad   (Multi-step ad timeline assembly)
                         - ripple_edit       (Clip trimming and gap closing)
                       Default: assemble_30s_ad

  --diagnose=<file>    Analyze raw log file or trace and output actionable fixes.

  --help, -h           Show this help message.
================================================================================
''');
  }

  Future<void> runDiagnosticsOnFile(String path) async {
    final file = File(path);
    if (!file.existsSync()) {
      stderr.writeln('Error: File not found at "$path"');
      exitCode = 1;
      return;
    }

    final content = await file.readAsString();
    stdout.writeln('\n================ DIAGNOSING LOG FILE: $path ================');
    final report = diagnosticEngine.analyzeText(content);
    _printDiagnosticReport(report);
  }

  Future<void> runScenario(String scenarioName) async {
    stdout.writeln('\n🚀 Launching Agent Evaluation Harness Scenario: "$scenarioName"...');
    final stopwatch = Stopwatch()..start();

    final workspace = Directory.systemTemp.createTempSync('shadow_harness_');
    final logs = <DiagnosticLogRecord>[];

    try {
      switch (scenarioName) {
        case 'assemble_30s_ad':
          await _runAssembleAdScenario(workspace, logs);
          break;
        case 'ripple_edit':
          await _runRippleEditScenario(workspace, logs);
          break;
        default:
          stderr.writeln('Error: Unknown scenario "$scenarioName"');
          printUsage();
          exitCode = 1;
          return;
      }

      stopwatch.stop();
      stdout.writeln('\n⏱️ Scenario completed in ${stopwatch.elapsedMilliseconds} ms.');
      stdout.writeln('🔍 Running LogDiagnosticEngine analysis on scenario logs...');

      final report = diagnosticEngine.analyzeRecords(logs);
      _printDiagnosticReport(report);
    } catch (e, stack) {
      logs.add(
        DiagnosticLogRecord(
          timestamp: DateTime.now(),
          level: 'error',
          category: 'system',
          message: 'Scenario crashed: $e',
          details: stack.toString(),
        ),
      );
      final report = diagnosticEngine.analyzeRecords(logs);
      _printDiagnosticReport(report);
      exitCode = 1;
    } finally {
      try {
        workspace.deleteSync(recursive: true);
      } catch (_) {}
    }
  }

  Future<void> _runAssembleAdScenario(
    Directory workspace,
    List<DiagnosticLogRecord> logs,
  ) async {
    final sourcePath = '${workspace.path}/source.mp4';
    File(sourcePath).writeAsBytesSync(List.filled(1024, 0));

    const durationTicks30s = 30 * 1000 * 1000;
    const videoTrackId = 'track_video_main';
    const audioTrackId = 'track_audio_music';
    const assetId = 'asset_source_video';

    final coreService = core.DefaultEditingService(
      initialDocument: core.ProjectDocument(
        name: 'Harness 30s Ad',
        profile: core.ProjectProfile.hd1080p(),
        timebase: core.Timebase.fps30(),
        tracks: <core.Track>[
          core.Track(
            id: videoTrackId,
            kind: core.TrackKind.video,
            position: 0,
            name: 'Main Video',
          ),
          core.Track(
            id: audioTrackId,
            kind: core.TrackKind.audio,
            position: 1,
            name: 'Music',
          ),
        ],
        assets: <String, core.Asset>{
          assetId: core.Asset(
            id: assetId,
            kind: core.AssetKind.video,
            uri: sourcePath,
            durationTicks: durationTicks30s,
            hash: '0' * 64,
          ),
        },
      ),
      projectFilePath: '${workspace.path}/project.shadow',
    );

    final editingAdapter = CoreEditingServiceAdapter(coreService);
    final registry = ToolRegistry()
      ..register(TimelineEditTool(editingAdapter));

    final permissionManager = permissions.PermissionManager();
    final toolExecutor = _HarnessToolAdapter(
      ToolExecutor(registry: registry, permissions: permissionManager),
      registry,
    );

    final approvalGate = _HarnessApprovalGate(
      permissionManager,
      workspaceRoot: workspace.path,
    );

    final credentials = InMemoryCredentialStore();
    await credentials.saveApiKey(providerId: 'mock', apiKey: 'test-harness-key');

    // Scripted model simulation for reproducible evaluation
    var decisionIndex = 0;
    final provider = MockProvider(
      id: 'mock',
      onStream: (request, cancel) async* {
        final system = request.messages.first.content ?? '';
        if (system.contains('planning stage')) {
          yield const AITextDeltaEvent(
            '{"steps":['
            '{"description":"Assemble part 1 of advertisement","expected_outcome":"first clip added"},'
            '{"description":"Assemble part 2 of advertisement","expected_outcome":"second clip added"}'
            ']}',
          );
          yield const AICompletedEvent(finishReason: 'stop');
          return;
        }

        final turn = decisionIndex++;
        if (turn == 0) {
          final args = jsonEncode({
            'label': 'assemble part 1',
            'operations': [
              {
                'type': 'add_clip',
                'target': videoTrackId,
                'payload': {
                  'kind': 'video',
                  'assetId': assetId,
                  'startTick': 0,
                  'durationTicks': 15 * 1000 * 1000,
                  'label': 'ad_scene_1',
                },
              },
            ],
          });
          yield AITextDeltaEvent(
            '{"action":"tool_calls","calls":[{"name":"timeline_edit","arguments":$args}]}',
          );
        } else if (turn == 1) {
          final args = jsonEncode({
            'label': 'assemble part 2',
            'operations': [
              {
                'type': 'add_clip',
                'target': videoTrackId,
                'payload': {
                  'kind': 'video',
                  'assetId': assetId,
                  'startTick': 15 * 1000 * 1000,
                  'durationTicks': 15 * 1000 * 1000,
                  'label': 'ad_scene_2',
                },
              },
            ],
          });
          yield AITextDeltaEvent(
            '{"action":"tool_calls","calls":[{"name":"timeline_edit","arguments":$args}]}',
          );
        } else {
          yield const AITextDeltaEvent(
            '{"action":"complete","summary":"30-second ad timeline successfully created","result":{"clips_added":2}}',
          );
        }
        yield const AICompletedEvent(finishReason: 'stop');
      },
    );

    final brain = ProviderAgentBrain(
      router: ProviderRouter(
        providers: <AIProvider>[provider],
        credentialStore: credentials,
      ),
      model: 'eval-harness-model',
      providerId: 'mock',
      tools: registry.all,
    );

    final controller = AgentController(
      brain: brain,
      toolExecutor: toolExecutor,
      approvalGate: approvalGate,
    );

    controller.events.listen((event) {
      final msg = '[${event.runtimeType}] $event';
      stdout.writeln('  ➜ $msg');
      logs.add(
        DiagnosticLogRecord(
          timestamp: DateTime.now(),
          level: 'info',
          category: 'agent',
          message: msg,
        ),
      );
    });

    final task = controller.createTask(
      request: 'Assemble a 30s advertisement from source video',
      workspaceRoot: workspace.path,
      projectRevision: coreService.revision,
    );

    final completer = Completer<ManagedTask>();
    controller.events.listen((event) {
      if (event.taskId != task.id) return;
      if (event is TaskCompleted || event is TaskFailed || event is TaskCancelled) {
        if (!completer.isCompleted) completer.complete(controller.task(task.id));
      }
    });

    final finishedTask = await completer.future.timeout(
      const Duration(seconds: 15),
      onTimeout: () => throw TimeoutException('Scenario timed out'),
    );

    final doc = coreService.currentDocument;
    final totalClips = doc.tracks.fold<int>(0, (acc, t) => acc + t.clips.length);

    stdout.writeln('\n📊 Final Timeline Document Status:');
    stdout.writeln('  • Revision: ${coreService.revision}');
    stdout.writeln('  • Total Clips: $totalClips');
    stdout.writeln('  • Task State: ${finishedTask.state.name}');

    if (finishedTask.state != ManagedTaskState.succeeded || totalClips != 2) {
      throw StateError('Evaluation failed: expected 2 clips on timeline, got $totalClips');
    }
  }

  Future<void> _runRippleEditScenario(
    Directory workspace,
    List<DiagnosticLogRecord> logs,
  ) async {
    const videoTrackId = 'track_video_main';
    const clip1Id = 'clip_1';
    const clip2Id = 'clip_2';

    final coreService = core.DefaultEditingService(
      initialDocument: core.ProjectDocument(
        name: 'Ripple Test',
        profile: core.ProjectProfile.hd1080p(),
        timebase: core.Timebase.fps30(),
        tracks: <core.Track>[
          core.Track(
            id: videoTrackId,
            kind: core.TrackKind.video,
            position: 0,
            name: 'Main Video',
            clips: [
              core.Clip(
                id: clip1Id,
                kind: core.ClipKind.video,
                assetId: 'asset_1',
                timelineStartTicks: 0,
                durationTicks: 5 * 1000 * 1000,
              ),
              core.Clip(
                id: clip2Id,
                kind: core.ClipKind.video,
                assetId: 'asset_2',
                timelineStartTicks: 5 * 1000 * 1000,
                durationTicks: 5 * 1000 * 1000,
              ),
            ],
          ),
        ],
        assets: <String, core.Asset>{
          'asset_1': core.Asset(
            id: 'asset_1',
            kind: core.AssetKind.video,
            uri: '${workspace.path}/source.mp4',
            durationTicks: 10 * 1000 * 1000,
            hash: '0' * 64,
          ),
          'asset_2': core.Asset(
            id: 'asset_2',
            kind: core.AssetKind.video,
            uri: '${workspace.path}/source.mp4',
            durationTicks: 10 * 1000 * 1000,
            hash: '0' * 64,
          ),
        },
      ),
      projectFilePath: '${workspace.path}/ripple.shadow',
    );

    final editingAdapter = CoreEditingServiceAdapter(coreService);
    final registry = ToolRegistry()..register(TimelineEditTool(editingAdapter));
    final permissionsManager = permissions.PermissionManager();
    final toolExecutor = _HarnessToolAdapter(
      ToolExecutor(registry: registry, permissions: permissionsManager),
      registry,
    );

    final credentials = InMemoryCredentialStore();
    await credentials.saveApiKey(providerId: 'mock', apiKey: 'test-harness-key');

    var decisionCount = 0;
    final provider = MockProvider(
      id: 'mock',
      onStream: (request, cancel) async* {
        final system = request.messages.first.content ?? '';
        if (system.contains('planning stage')) {
          yield const AITextDeltaEvent(
            '{"steps":[{"description":"Ripple delete first clip","expected_outcome":"clip 2 shifted to 0"}]}',
          );
          yield const AICompletedEvent(finishReason: 'stop');
          return;
        }

        if (decisionCount++ == 0) {
          final args = jsonEncode({
            'label': 'ripple delete clip 1',
            'operations': [
              {
                'type': 'ripple_delete',
                'target': clip1Id,
              },
            ],
          });
          yield AITextDeltaEvent(
            '{"action":"tool_calls","calls":[{"name":"timeline_edit","arguments":$args}]}',
          );
        } else {
          yield const AITextDeltaEvent(
            '{"action":"complete","summary":"Ripple delete completed successfully"}',
          );
        }
        yield const AICompletedEvent(finishReason: 'stop');
      },
    );

    final brain = ProviderAgentBrain(
      router: ProviderRouter(
        providers: <AIProvider>[provider],
        credentialStore: credentials,
      ),
      model: 'eval-harness-model',
      providerId: 'mock',
      tools: registry.all,
    );

    final controller = AgentController(
      brain: brain,
      toolExecutor: toolExecutor,
      approvalGate: _HarnessApprovalGate(permissionsManager, workspaceRoot: workspace.path),
    );

    final task = controller.createTask(
      request: 'Ripple delete first clip and close the gap',
      workspaceRoot: workspace.path,
      projectRevision: coreService.revision,
    );

    final completer = Completer<ManagedTask>();
    controller.events.listen((event) {
      final msg = '[${event.runtimeType}] $event';
      stdout.writeln('  ➜ $msg');
      logs.add(
        DiagnosticLogRecord(
          timestamp: DateTime.now(),
          level: 'info',
          category: 'agent',
          message: msg,
        ),
      );
      if (event.taskId == task.id &&
          (event is TaskCompleted || event is TaskFailed || event is TaskCancelled)) {
        if (!completer.isCompleted) completer.complete(controller.task(task.id));
      }
    });

    await completer.future.timeout(const Duration(seconds: 10));

    final doc = coreService.currentDocument;
    final track = doc.tracks.first;
    stdout.writeln('  • Remaining clips on track: ${track.clips.length}');
    if (track.clips.isNotEmpty) {
      stdout.writeln('  • First clip startTick: ${track.clips.first.timelineStartTicks}');
    }

    if (track.clips.length != 1 || track.clips.first.timelineStartTicks != 0) {
      throw StateError('Ripple delete failed: clip 2 was not shifted to tick 0');
    }
  }

  void _printDiagnosticReport(DiagnosticReport report) {
    stdout.writeln('\n┌───────────────────────────────────────────────────────────┐');
    stdout.writeln('│                  DIAGNOSTIC REPORT SUMMARY                │');
    stdout.writeln('├───────────────────────────────────────────────────────────┤');
    stdout.writeln('│ Analyzed log records: ${report.analyzedCount.toString().padRight(36)}│');
    stdout.writeln('│ Issues detected:     ${report.issues.length.toString().padRight(36)}│');
    stdout.writeln('│ Errors:              ${report.errorCount.toString().padRight(36)}│');
    stdout.writeln('│ Warnings:            ${report.warningCount.toString().padRight(36)}│');
    stdout.writeln('├───────────────────────────────────────────────────────────┤');
    stdout.writeln('│ Status: ${report.summary.padRight(50)}│');
    stdout.writeln('│ الحالة: ${report.summaryAr.padRight(50)}│');
    stdout.writeln('└───────────────────────────────────────────────────────────┘');

    if (!report.hasIssues) {
      stdout.writeln('\n✅ [HEALTH CHECK PASSED] No errors or anomalies detected.');
      return;
    }

    stdout.writeln('\n⚠️  DETECTED ISSUES & ACTIONABLE FIXES:');
    for (var i = 0; i < report.issues.length; i++) {
      final issue = report.issues[i];
      final index = i + 1;
      stdout.writeln('\n[$index] [${issue.severity.name.toUpperCase()}] ${issue.code}');
      stdout.writeln('    Title:       ${issue.title}');
      stdout.writeln('    العنوان:     ${issue.titleAr}');
      stdout.writeln('    Description: ${issue.description}');
      stdout.writeln('    الوصف:       ${issue.descriptionAr}');
      stdout.writeln('    🔧 Recommended Fix:');
      stdout.writeln('       ➜ ${issue.recommendedFix}');
      stdout.writeln('       ➜ ${issue.recommendedFixAr}');
      if (issue.evidence != null) {
        stdout.writeln('    Evidence:    ${issue.evidence}');
      }
    }
  }
}
