import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  // Measure the same bundled variable font as Android, rather than test Ahem.
  final loader = FontLoader('Inter')
    ..addFont(
      File('assets/fonts/Inter-Variable.ttf')
          .readAsBytes()
          .then(ByteData.sublistView),
    );
  await loader.load();
  await testMain();
}
