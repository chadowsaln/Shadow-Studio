import 'package:flutter/material.dart';

import 'src/app.dart';
import 'src/security/team_access_gate.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Transparent unless the build defines TEAM_CODE_HASH.
  runApp(const TeamAccessGate(child: ShadowStudioApp()));
}
