import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_adb_manager/core/preferences.dart';

void main() {
  test('all UI languages have a complete catalog, native menus and a README', () {
    Map<String, Object?> catalog(String code) {
      final file = File('lib/l10n/app_$code.arb');

      return jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
    }

    final english = catalog('en');

    for (final language in languages.keys) {
      final entries = catalog(language);

      expect(entries.keys.toSet(), english.keys.toSet(), reason: language);
      expect(entries['@@locale'], language);

      for (final entry in entries.entries) {
        expect((entry.value! as String).trim(), isNotEmpty, reason: '$language/${entry.key}');
      }

      final menu = File('macos/xtool/Resources/$language.lproj/Localizable.strings');
      final readme = File(language == 'en' ? 'README.md' : 'docs/README.$language.md');

      expect(menu.existsSync(), isTrue);
      expect(readme.readAsStringSync(), contains('screenshots/apps-$language.png'));
    }
  });
}
