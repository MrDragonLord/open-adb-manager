import 'package:material_ui/material_ui.dart';

import '../core/deck.dart';
import '../core/models.dart';
import '../l10n/generated/strings.dart';

const brand = 'Open ADB Manager';
const appVersion = '0.1.0';

class DeckScope extends InheritedNotifier<Deck> {
  const DeckScope({required Deck controller, required super.child, super.key})
    : super(notifier: controller);
}

extension WorkspaceContext on BuildContext {
  Deck get deck => dependOnInheritedWidgetOfExactType<DeckScope>()!.notifier!;

  Strings get s => Strings.of(this);

  Palette get colors => Palette(Theme.of(this).brightness == Brightness.dark);
}

extension Names on Strings {
  String section(Workspace value) => switch (value) {
    Workspace.apps => apps,
    Workspace.tools => tools,
    Workspace.console => console,
    Workspace.settings => settings,
    Workspace.about => about,
  };

  String filter(PackageFilter value) => switch (value) {
    PackageFilter.all => all,
    PackageFilter.system => system,
    PackageFilter.user => user,
    PackageFilter.disabled => disabled,
    PackageFilter.removed => removed,
  };

  String column(SortField value) => switch (value) {
    SortField.name => appName,
    SortField.package => packageName,
    SortField.version => version,
    SortField.size => size,
  };

  String action(PackageAction value) => switch (value) {
    PackageAction.disable => disable,
    PackageAction.enable => enable,
    PackageAction.uninstall => uninstall,
    PackageAction.restore => restore,
    PackageAction.export => exportApk,
    PackageAction.stop => stopApp,
    PackageAction.clear => clearData,
    PackageAction.launch => launch,
    PackageAction.details => details,
  };

  String deviceStatus(Device? device) => switch (device?.state) {
    'device' => connected,
    'unauthorized' => unauthorized,
    null => noDevice,
    _ => offline,
  };
}

class Palette {
  const Palette(this.dark);

  final bool dark;

  Color get canvas => dark ? const Color(0xff0e1117) : const Color(0xfff0f3f7);

  Color get panel => dark ? const Color(0xff161b23) : const Color(0xffffffff);

  Color get bar => dark ? const Color(0xff131820) : const Color(0xffffffff);

  Color get layer => dark ? const Color(0xff1e2530) : const Color(0xfff4f6fa);

  Color get hover => dark ? const Color(0xff252e3b) : const Color(0xffe9eef4);

  Color get border => dark ? const Color(0xff2a323e) : const Color(0xffdce2eb);

  Color get divider => dark ? const Color(0xff242c37) : const Color(0xffe8ecf1);

  Color get text => dark ? const Color(0xfff0f4fa) : const Color(0xff172335);

  Color get soft => dark ? const Color(0xffa7b3c5) : const Color(0xff526279);

  Color get muted => dark ? const Color(0xff8997ad) : const Color(0xff64748b);

  Color get accent => dark ? const Color(0xff57dfbc) : const Color(0xff087e67);

  Color get onAccent => dark ? const Color(0xff062f28) : Colors.white;

  Color get tint => dark ? const Color(0xff183631) : const Color(0xffdef5ee);

  Color get blue => dark ? const Color(0xff83afff) : const Color(0xff3068c0);

  Color get purple => dark ? const Color(0xffafa1ff) : const Color(0xff7255c6);

  Color get warning => dark ? const Color(0xffffc775) : const Color(0xff9a5c0c);

  Color get danger => dark ? const Color(0xffff8c95) : const Color(0xffbd3147);

  Color get selected => Color.alphaBlend(accent.withValues(alpha: .10), panel);

  ThemeData theme() {
    final brightness = dark ? Brightness.dark : Brightness.light;
    final scheme = ColorScheme.fromSeed(
      seedColor: accent,
      brightness: brightness,
      primary: accent,
      onPrimary: onAccent,
      surface: panel,
      onSurface: text,
      onSurfaceVariant: soft,
      error: danger,
      outline: border,
    );

    final rounded = RoundedRectangleBorder(borderRadius: BorderRadius.circular(9));
    final input = OutlineInputBorder(
      borderRadius: BorderRadius.circular(9),
      borderSide: BorderSide(color: border),
    );

    return ThemeData(
      brightness: brightness,
      fontFamily: 'Inter',
      colorScheme: scheme,
      scaffoldBackgroundColor: canvas,
      dividerColor: divider,
      disabledColor: muted.withValues(alpha: .55),
      hoverColor: hover,
      highlightColor: accent.withValues(alpha: .06),
      visualDensity: VisualDensity.compact,
      splashFactory: NoSplash.splashFactory,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: accent,
        selectionColor: accent.withValues(alpha: .26),
      ),
      iconTheme: IconThemeData(size: 18, color: soft),
      textTheme: TextTheme(
        bodyMedium: TextStyle(fontSize: 13, height: 1.45, color: text),
        bodySmall: TextStyle(fontSize: 12, height: 1.45, color: soft),
        titleMedium: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: text),
      ),
      inputDecorationTheme: InputDecorationThemeData(
        isDense: true,
        filled: true,
        fillColor: canvas,
        border: input,
        enabledBorder: input,
        focusedBorder: input.copyWith(borderSide: BorderSide(color: accent, width: 1.3)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 13),
        labelStyle: TextStyle(fontSize: 13, color: soft),
        hintStyle: TextStyle(fontSize: 13, color: muted),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: panel,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: border),
          borderRadius: BorderRadius.circular(18),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: layer,
        surfaceTintColor: Colors.transparent,
        elevation: 10,
        shape: rounded.copyWith(side: BorderSide(color: border)),
        textStyle: TextStyle(color: text, fontSize: 13, fontFamily: 'Inter'),
      ),
      tooltipTheme: TooltipThemeData(
        waitDuration: const Duration(milliseconds: 450),
        decoration: BoxDecoration(color: text, borderRadius: BorderRadius.circular(7)),
        textStyle: TextStyle(color: canvas, fontFamily: 'Inter', fontSize: 12),
      ),
      checkboxTheme: CheckboxThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
        side: BorderSide(color: muted, width: 1.35),
        checkColor: WidgetStatePropertyAll(onAccent),
      ),
      scrollbarTheme: ScrollbarThemeData(
        radius: const Radius.circular(8),
        thickness: const WidgetStatePropertyAll(6),
        thumbColor: WidgetStatePropertyAll(muted.withValues(alpha: .38)),
      ),
      dividerTheme: DividerThemeData(thickness: 1, space: 1, color: divider),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: text,
        contentTextStyle: TextStyle(color: canvas, fontFamily: 'Inter', fontSize: 13),
        shape: rounded,
      ),
    );
  }
}
