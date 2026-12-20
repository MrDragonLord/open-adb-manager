import 'package:flutter/services.dart';

/// Use the actual desktop fonts so widget tests catch clipping in translated text.
Future<void> loadFonts() async {
  for (final (family, path) in [
    ('Inter', 'assets/fonts/Inter.ttf'),
    ('JetBrains Mono', 'assets/fonts/JetBrainsMono.ttf'),
    ('MaterialIcons', 'fonts/MaterialIcons-Regular.otf'),
    ('packages/lucide_icons_flutter/Lucide', 'packages/lucide_icons_flutter/assets/lucide.ttf'),
  ]) {
    final font = FontLoader(family)..addFont(rootBundle.load(path));

    await font.load();
  }
}
