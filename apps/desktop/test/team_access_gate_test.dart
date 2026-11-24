import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:desktop/src/security/team_access_gate.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

const _code = 'shadow-team';
final _hash = sha256.convert(utf8.encode(_code)).toString();

const _childKey = Key('unlocked-child');
const _child =
    MaterialApp(home: Scaffold(body: Text('studio', key: _childKey)));

void main() {
  late Directory tempDir;
  late String unlockPath;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('team_gate_test_');
    unlockPath = p.join(tempDir.path, 'cfg', 'team_unlock');
  });

  tearDown(() => tempDir.deleteSync(recursive: true));

  Widget gate({String? hash}) => TeamAccessGate(
        expectedHashOverride: hash,
        unlockFilePath: unlockPath,
        child: _child,
      );

  /// The gate does real file I/O. I/O started inside the fake-async test zone
  /// never completes, so the triggering action must start in the real zone;
  /// the frame is pumped afterwards to show the resulting state.
  Future<void> inRealZone(
    WidgetTester tester,
    Future<void> Function() action,
  ) async {
    await tester.runAsync(() async {
      await action();
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pump();
  }

  Future<void> mount(WidgetTester tester, String hash) =>
      inRealZone(tester, () => tester.pumpWidget(gate(hash: hash)));

  Future<void> unlockWith(WidgetTester tester, String code) async {
    await tester.enterText(find.byType(TextField), code);
    await inRealZone(tester, () => tester.tap(find.text('Unlock')));
  }

  testWidgets('is transparent when no hash is configured', (tester) async {
    await tester.pumpWidget(gate());
    expect(find.byKey(_childKey), findsOneWidget);
    expect(File(unlockPath).existsSync(), isFalse);
  });

  testWidgets('locks, rejects a wrong code, then unlocks with the right one',
      (tester) async {
    await mount(tester, _hash);
    expect(find.text('Team access code'), findsOneWidget);
    expect(find.byKey(_childKey), findsNothing);

    await unlockWith(tester, 'wrong');
    expect(find.text('Invalid access code.'), findsOneWidget);
    expect(find.byKey(_childKey), findsNothing);

    await unlockWith(tester, _code);
    expect(find.byKey(_childKey), findsOneWidget);
    expect(File(unlockPath).readAsStringSync(), _hash);
  });

  testWidgets('accepts an upper-case configured hash', (tester) async {
    await mount(tester, _hash.toUpperCase());
    await unlockWith(tester, _code);
    expect(find.byKey(_childKey), findsOneWidget);
  });

  testWidgets('stays unlocked on restart when the flag matches',
      (tester) async {
    File(unlockPath)
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(_hash);
    await mount(tester, _hash);
    expect(find.byKey(_childKey), findsOneWidget);
  });

  testWidgets('ignores a flag written for a different code', (tester) async {
    File(unlockPath)
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(sha256.convert(utf8.encode('old')).toString());
    await mount(tester, _hash);
    expect(find.byKey(_childKey), findsNothing);
    expect(find.text('Team access code'), findsOneWidget);
  });
}
