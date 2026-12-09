// Captures the README screenshots in the light theme.
//
// Run from `apps/sangmorse_app` with:
//
//   flutter test tool/capture_screenshots.dart
//
// The PNGs are written to `screenshots/` at the repository root. This file is a
// tool, not part of the regular test suite, so `flutter test` never runs it by
// accident.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sangmorse_app/app.dart';
import 'package:sangmorse_app/data/progress_controller.dart';
import 'package:sangmorse_app/data/progress_models.dart';

import '../test/support/fakes.dart';

const _width = 1440.0;
const _height = 1000.0;
const _pixelRatio = 1.5;
const _rootKey = Key('screenshotRoot');

String _flutterRoot() {
  final fromEnv = Platform.environment['FLUTTER_ROOT'];
  if (fromEnv != null && fromEnv.isNotEmpty) return fromEnv;

  // `flutter test` runs the Dart SDK from inside the Flutter installation.
  var directory = File(Platform.resolvedExecutable).parent;
  for (var depth = 0; depth < 6; depth++) {
    final fonts = Directory(
      '${directory.path}/bin/cache/artifacts/material_fonts',
    );
    if (fonts.existsSync()) return directory.path;
    final parent = directory.parent;
    if (parent.path == directory.path) break;
    directory = parent;
  }

  throw StateError(
    'Could not locate FLUTTER_ROOT. Set the FLUTTER_ROOT environment '
    'variable to your Flutter SDK path.',
  );
}

Future<void> _loadFonts() async {
  final flutterRoot = _flutterRoot();
  final materialIcons = File(
    '$flutterRoot/bin/cache/artifacts/material_fonts/materialicons-regular.otf',
  );
  if (!materialIcons.existsSync()) {
    throw StateError(
      'MaterialIcons not found at ${materialIcons.path}. '
      'Run the capture tool through `flutter test`.',
    );
  }

  Future<void> load(String family, List<String> paths) async {
    final loader = FontLoader(family);
    for (final path in paths) {
      final bytes = File(path).readAsBytesSync();
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
  }

  await load('Be Vietnam Pro', [
    'assets/fonts/BeVietnamPro-Regular.ttf',
    'assets/fonts/BeVietnamPro-Bold.ttf',
  ]);
  await load('JetBrains Mono', [
    'assets/fonts/JetBrainsMono-Regular.ttf',
    'assets/fonts/JetBrainsMono-Bold.ttf',
  ]);
  await load('MaterialIcons', [materialIcons.path]);
}

Directory _repositoryRoot() {
  var directory = Directory.current;
  while (!Directory('${directory.path}/.git').existsSync()) {
    final parent = directory.parent;
    if (parent.path == directory.path) return Directory.current;
    directory = parent;
  }
  return directory;
}

Future<void> _capture(WidgetTester tester, String name) async {
  await tester.pumpAndSettle();
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(_rootKey),
  );
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: _pixelRatio);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    final file = File(
      '${_repositoryRoot().path}${Platform.pathSeparator}screenshots'
      '${Platform.pathSeparator}$name.png',
    );
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes!.buffer.asUint8List(), flush: true);
    // ignore: avoid_print
    print('wrote ${file.path}');
  });
}

Future<void> _selectTab(WidgetTester tester, String label) async {
  await tester.tap(
    find.descendant(
      of: find.byType(NavigationRail),
      matching: find.text(label),
    ),
  );
  await tester.pumpAndSettle();
}

Future<ProgressController> _seededController() async {
  final now = DateTime(2026, 12, 9, 18, 30);
  final controller = ProgressController(
    store: MemoryProgressStore(),
    clock: () => now,
  );
  await controller.load();
  await controller.updateSettings(
    controller.data.settings.copyWith(
      themeMode: 'light',
      language: 'vi',
      wpm: 20,
      toneHz: 650,
      customSymbols: const {'Y': '..--'},
    ),
  );
  final scores = [100, 96, 92, 88, 100, 84, 94, 98, 90, 100];
  for (var i = 0; i < scores.length; i++) {
    final score = scores[i];
    await controller.recordAttempt(
      PracticeAttempt(
        id: 'readme-$i',
        at: now.subtract(Duration(days: i)),
        target: 'PARIS PARIS',
        input: score == 100 ? 'PARIS PARIS' : 'PARIS PAR1S',
        score: score,
        wpm: 20,
        toneHz: 650,
        confusion: score < 90 ? const {'S->5': 1, 'I->1': 1} : const {},
        mode: i.isEven ? 'practice' : 'self_test',
      ),
    );
  }
  return controller;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(_loadFonts);

  testWidgets('capture the light-theme README screenshots', (tester) async {
    tester.view.physicalSize = const Size(_width, _height);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final controller = await _seededController();

    await tester.pumpWidget(
      RepaintBoundary(
        key: _rootKey,
        child: SangmorseApp(
          player: FakeMorsePlayer(),
          progress: controller,
          showSplash: false,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await _capture(tester, 'home');

    await _selectTab(tester, 'Bảng mã');
    await _capture(tester, 'morse-table');

    await _selectTab(tester, 'Hiệu chỉnh');
    await _capture(tester, 'calibration');

    await _selectTab(tester, 'Thi LAN');
    await _capture(tester, 'lan-exam');

    await _selectTab(tester, 'Tiến độ');
    await _capture(tester, 'progress');

    await _selectTab(tester, 'Cài đặt');
    await _capture(tester, 'settings');

    await tester.ensureVisible(find.byKey(const Key('aboutRepoLink')));
    await _capture(tester, 'settings-about');

    await _selectTab(tester, 'Luyện tập');
    await tester.ensureVisible(find.byKey(const Key('openSelfTest')));
    await tester.tap(find.byKey(const Key('openSelfTest')));
    await _capture(tester, 'self-test');
  });
}
