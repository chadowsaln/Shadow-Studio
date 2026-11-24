import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../agent/agent_settings.dart';

/// Opt-in team lock for private builds.
///
/// Build with `--dart-define=TEAM_CODE_HASH=<sha256-hex>` to require a shared
/// team code before the app opens. With no define (the default), the gate is
/// transparent and the app behaves exactly as before.
///
/// This is a deterrent for a private team build, not cryptographic DRM: anyone
/// who can patch the binary can bypass it. Pair it with distribution control
/// and OS user permissions.
class TeamAccessGate extends StatefulWidget {
  const TeamAccessGate({
    super.key,
    required this.child,
    this.expectedHashOverride,
    this.unlockFilePath,
  });

  final Widget child;

  /// Overrides the build-time hash; tests use this to exercise the lock.
  final String? expectedHashOverride;

  /// Overrides where the unlock flag is stored; tests use a temp directory.
  final String? unlockFilePath;

  /// SHA-256 of the shared team code, injected at build time.
  static const String expectedHash = String.fromEnvironment('TEAM_CODE_HASH');

  @override
  State<TeamAccessGate> createState() => _TeamAccessGateState();
}

class _TeamAccessGateState extends State<TeamAccessGate> {
  final TextEditingController _codeController = TextEditingController();
  bool? _unlocked;
  bool _checking = false;
  String? _error;

  String get _expectedHash =>
      (widget.expectedHashOverride ?? TeamAccessGate.expectedHash).trim();

  bool get _gateEnabled => _expectedHash.isNotEmpty;

  String get _unlockPath =>
      widget.unlockFilePath ??
      p.join(defaultAgentConfigDirectory(), 'team_unlock');

  @override
  void initState() {
    super.initState();
    if (!_gateEnabled) {
      // Resolved synchronously: calling setState from initState asserts.
      _unlocked = true;
      return;
    }
    _load();
  }

  /// Compares hex digests case-insensitively; the define may be upper-case.
  bool _matchesExpected(String digest) =>
      digest.trim().toLowerCase() == _expectedHash.toLowerCase();

  Future<void> _load() async {
    var unlocked = false;
    try {
      final flag = File(_unlockPath);
      if (await flag.exists()) {
        unlocked = _matchesExpected(await flag.readAsString());
      }
    } catch (_) {
      // Fall through to the lock screen.
    }
    if (!mounted) return;
    setState(() => _unlocked = unlocked);
  }

  Future<void> _submit() async {
    if (_checking) return;
    final input = _codeController.text.trim();
    if (input.isEmpty) {
      setState(() => _error = 'Enter the team access code.');
      return;
    }
    setState(() {
      _checking = true;
      _error = null;
    });
    final digest = sha256.convert(utf8.encode(input)).toString();
    if (!_matchesExpected(digest)) {
      setState(() {
        _checking = false;
        _error = 'Invalid access code.';
      });
      return;
    }
    try {
      final flag = File(_unlockPath);
      await flag.parent.create(recursive: true);
      await flag.writeAsString(digest, flush: true);
    } catch (_) {
      // Unlock for this session even if the flag cannot be written.
    }
    if (!mounted) return;
    setState(() {
      _checking = false;
      _unlocked = true;
    });
  }

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_unlocked == null) {
      return const MaterialApp(
        home: Scaffold(body: Center(child: CircularProgressIndicator())),
      );
    }
    if (_unlocked == true) return widget.child;
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(Icons.lock_outline, size: 48),
                  const SizedBox(height: 16),
                  const Text(
                    'Shadow Studio',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'This build is reserved for the team. '
                    'Enter the shared access code to continue.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 20),
                  TextField(
                    controller: _codeController,
                    obscureText: true,
                    autocorrect: false,
                    enableSuggestions: false,
                    onSubmitted: (_) => _submit(),
                    decoration: const InputDecoration(
                      labelText: 'Team access code',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _checking ? null : _submit,
                    child: _checking
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Unlock'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
