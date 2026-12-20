// Run flutter test tool/render.dart for launcher icons and local layout previews.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:open_adb_manager/core/deck.dart';
import 'package:open_adb_manager/core/models.dart';
import 'package:open_adb_manager/core/preferences.dart';
import 'package:open_adb_manager/main.dart';
import 'package:open_adb_manager/ui/artwork.dart';

import 'fonts.dart';
import 'sample_device.dart';

Future<void> dartIcons() async {
  final frames = <img.Image>[];

  for (final size in [16, 24, 32, 48, 64, 128, 256, 512, 1024]) {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final square = Size.square(size.toDouble());

    const AppIconPainter().paint(canvas, square);
    final picture = recorder.endRecording();
    final bitmap = await picture.toImage(size, size);
    final bytes = await bitmap.toByteData(format: ui.ImageByteFormat.png);
    final png = bytes!.buffer.asUint8List();

    if (size <= 256) {
      frames.add(img.decodePng(png)!);
    }

    if (size != 24 && size != 48) {
      const mac = 'macos/Runner/Assets.xcassets/AppIcon.appiconset';

      await File('$mac/app_icon_$size.png').writeAsBytes(png);
    }

    if (size == 256) {
      await File('linux/open-adb-manager.png').writeAsBytes(png);
    }

    picture.dispose();
    bitmap.dispose();
  }

  final ico = img.IcoEncoder().encodeImages(frames);
  await File('windows/runner/resources/app_icon.ico').writeAsBytes(ico);
}

void main() {
  testWidgets('Export desktop icons and local layout previews', (tester) async {
    await tester.runAsync(() async {
      await loadFonts();
      await dartIcons();
      await Directory('.local').create(recursive: true);
    });

    final view = tester.view;
    view.devicePixelRatio = 1;
    view.physicalSize = const Size(1320, 820);

    addTearDown(view.resetPhysicalSize);
    addTearDown(view.resetDevicePixelRatio);

    final key = GlobalKey();
    final deck = Deck(Preferences(language: 'ru', catalog: false), client: SampleAdb());
    addTearDown(deck.dispose);

    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: OpenAdbManager(controller: deck),
      ),
    );

    Future<void> capture(String name) async {
      await tester.pumpAndSettle();
      final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;

      await tester.runAsync(() async {
        final image = await boundary.toImage();
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        await File('$name.png').writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
    }

    await capture('.local/connect-ru');

    await deck.refresh();
    await capture('.local/apps-ru');

    for (final language in ['en', 'de', 'es']) {
      deck.preferences.language = language;
      deck.preferences.appearance = language == 'de' ? Appearance.light : Appearance.dark;
      deck.change();

      await capture('.local/apps-$language');
    }

    deck.preferences.language = 'ru';
    deck.preferences.appearance = Appearance.dark;
    deck.navigate(Workspace.tools);
    await capture('.local/tools-ru');

    deck.navigate(Workspace.console);
    await capture('.local/console');

    deck.navigate(Workspace.settings);
    await capture('.local/settings');

    deck.navigate(Workspace.apps);
    view.physicalSize = const Size(860, 560);
    await capture('.local/narrow');
  });
}
