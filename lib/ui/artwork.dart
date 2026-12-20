import 'dart:math' as math;

import '../core/models.dart';
import 'kit.dart';

class BrandMark extends StatelessWidget {
  const BrandMark({this.size = 38, super.key});

  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: const AppIconPainter(),
  );
}

/// An open USB cable frames the shell prompt. The launcher icons and the
/// in-app mark use this same drawing, including the small 16 px variant.
class AppIconPainter extends CustomPainter {
  const AppIconPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final small = size.shortestSide <= 24;
    const gradient = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xff6cffcc), Color(0xff33d8bf), Color(0xff379bea)],
      stops: [0, .48, 1],
    );

    canvas.save();
    canvas.scale(size.width / 64, size.height / 64);
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTRB(6, 9, 58, 59), const Radius.circular(15)),
      Paint()..color = const Color(0xff0d2435),
    );

    final cable = Path()
      ..moveTo(35, 9)
      ..lineTo(21, 9)
      ..cubicTo(12, 9, 6, 15, 6, 24)
      ..lineTo(6, 43)
      ..cubicTo(6, 53, 12, 58, 21, 58)
      ..lineTo(43, 58)
      ..cubicTo(53, 58, 58, 52, 58, 43)
      ..lineTo(58, 23);

    canvas.drawPath(
      cable,
      Paint()
        ..shader = gradient.createShader(const Rect.fromLTWH(3, 5, 58, 56))
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = small ? 8 : 7,
    );

    final tip = Paint()..color = const Color(0xff60f4cc);
    final contact = RRect.fromRectAndRadius(
      const Rect.fromLTRB(41, 4, 53, 14),
      const Radius.circular(1.5),
    );
    final sleeve = RRect.fromRectAndRadius(
      const Rect.fromLTRB(29, 1.5, 44, 16.5),
      const Radius.circular(3.2),
    );

    canvas.drawRRect(contact, Paint()..color = const Color(0xffb7ffea));
    canvas.drawRRect(sleeve, tip);

    if (!small) {
      final slots = Paint()..color = const Color(0xff16435a);

      for (final y in [6.8, 11.2]) {
        canvas.drawRect(Rect.fromCenter(center: Offset(48.5, y), width: 3, height: 2), slots);
      }
    }

    final prompt = Path()
      ..moveTo(19.5, 25.5)
      ..lineTo(28, 34)
      ..lineTo(19.5, 42.5);

    final stroke = Paint()
      ..color = const Color(0xffe6fff7)
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round
      ..strokeWidth = small ? 6.5 : 5.3;

    canvas.drawPath(prompt, stroke);
    stroke.color = const Color(0xff61f4ce);
    canvas.drawLine(const Offset(35, 42.5), const Offset(45, 42.5), stroke);
    canvas.restore();
  }

  @override
  bool shouldRepaint(AppIconPainter oldDelegate) => false;
}

class ConnectionArt extends CustomPainter {
  const ConnectionArt(this.palette);

  final Palette palette;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 340, size.height / 180);

    final c = palette;
    final mint = c.accent;
    final outline = c.dark ? const Color(0xff53657b) : const Color(0xff98a9c1);
    final interior = c.dark ? const Color(0xff1a2431) : const Color(0xffeff5fc);

    final glow = Paint()
      ..shader = RadialGradient(
        colors: [mint.withValues(alpha: .13), mint.withValues(alpha: 0)],
      ).createShader(const Rect.fromLTWH(52, -25, 236, 236));

    canvas.drawRect(const Rect.fromLTWH(0, 0, 340, 180), glow);

    for (var x = 10.0; x <= 330; x += 16) {
      for (var y = 10.0; y <= 170; y += 16) {
        final distance = math.sqrt(math.pow((x - 170) / 168, 2) + math.pow((y - 90) / 92, 2));

        if (distance < 1) {
          canvas.drawCircle(
            Offset(x, y),
            1.15,
            Paint()..color = outline.withValues(alpha: 1 - distance),
          );
        }
      }
    }

    void box(Rect rect, double radius, Color fill, Color border, [double stroke = 1.6]) {
      final rounded = RRect.fromRectAndRadius(rect, Radius.circular(radius));

      canvas.drawRRect(rounded, Paint()..color = fill);
      canvas.drawRRect(
        rounded,
        Paint()
          ..color = border
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke,
      );
    }

    void line(Offset start, Offset end, Color color, [double width = 2]) {
      canvas.drawLine(
        start,
        end,
        Paint()
          ..strokeWidth = width
          ..color = color
          ..strokeCap = StrokeCap.round,
      );
    }

    box(const Rect.fromLTWH(62, 47, 134, 87), 8, interior, outline);
    box(const Rect.fromLTWH(69, 54, 120, 74), 4, c.canvas, c.border, 1);
    box(const Rect.fromLTWH(48, 132, 162, 8), 4, interior, outline);
    line(const Offset(117, 135), const Offset(141, 135), outline);

    canvas.save();
    canvas.translate(109, 71);
    const AppIconPainter().paint(canvas, const Size.square(40));
    canvas.restore();

    final cable = Path()
      ..moveTo(170, 140)
      ..lineTo(170, 147)
      ..quadraticBezierTo(170, 158, 181, 158)
      ..lineTo(230, 158)
      ..quadraticBezierTo(242, 158, 242, 146)
      ..lineTo(242, 135);

    canvas.drawPath(
      cable,
      Paint()
        ..color = mint
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );

    box(const Rect.fromLTWH(213, 22, 58, 116), 11, interior, mint, 2.1);
    box(const Rect.fromLTWH(218, 27, 48, 106), 7, c.tint, c.tint);
    line(const Offset(237, 31), const Offset(247, 31), mint, 2.8);
    line(const Offset(234, 129), const Offset(250, 129), mint);

    for (final radius in [10.0, 18.0]) {
      canvas.drawArc(
        Rect.fromCircle(center: const Offset(242, 88), radius: radius),
        -math.pi * .755,
        math.pi * .51,
        false,
        Paint()
          ..color = mint
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round,
      );
    }

    canvas.drawCircle(const Offset(242, 87), 2.6, Paint()..color = mint);

    for (final point in [const Offset(79, 25), const Offset(296, 101), const Offset(39, 82)]) {
      line(point - const Offset(0, 4), point + const Offset(0, 4), mint, 1.7);
      line(point - const Offset(4, 0), point + const Offset(4, 0), mint, 1.7);
    }

    canvas.drawCircle(const Offset(289, 49), 3.5, Paint()..color = c.blue);
    canvas.drawCircle(const Offset(161, 21), 2.5, Paint()..color = c.purple);
  }

  @override
  bool shouldRepaint(ConnectionArt oldDelegate) => oldDelegate.palette.dark != palette.dark;
}

class PackageIcon extends StatelessWidget {
  const PackageIcon(this.app, {this.size = 36, super.key});

  final AppEntry app;
  final double size;

  static const _colors = [
    Color(0xff367dff),
    Color(0xff8053da),
    Color(0xff12a689),
    Color(0xffd96164),
    Color(0xff1f96cb),
    Color(0xffdf8341),
    Color(0xff506dcc),
    Color(0xffca5693),
  ];

  IconData get _glyph {
    final id = app.id.toLowerCase();

    for (final e in const {
      'aegis': LucideIcons.shieldCheck,
      'gearhead': LucideIcons.navigation,
      'webview': LucideIcons.globe,
      'recorder': LucideIcons.audioLines,
      'store': LucideIcons.shoppingBag,
      'bluetooth': LucideIcons.bluetooth,
      'weather': LucideIcons.cloudSun,
      'calculator': LucideIcons.calculator,
      'calendar': LucideIcons.calendarDays,
      'camera': LucideIcons.camera,
      'clock': LucideIcons.clock,
      'contacts': LucideIcons.contact,
      'settings': LucideIcons.settings,
      'mail': LucideIcons.mail,
      'gallery': LucideIcons.images,
      'music': LucideIcons.music2,
      'phone': LucideIcons.phone,
      'message': LucideIcons.messageSquare,
      'wifi': LucideIcons.wifi,
      'print': LucideIcons.printer,
      'map': LucideIcons.mapPinned,
      'download': LucideIcons.download,
      'wallpaper': LucideIcons.image,
      'android': LucideIcons.bot,
    }.entries) {
      if (id.contains(e.key)) {
        return e.value;
      }
    }

    return LucideIcons.package;
  }

  Widget _placeholder() {
    final seed = app.id.codeUnits.fold<int>(0, (a, b) => a * 31 + b);
    final color = _colors[seed % _colors.length];

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * .29),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color.lerp(color, Colors.white, .18)!, color],
        ),
      ),
      child: Icon(_glyph, size: size * .57, color: Colors.white),
    );
  }

  @override
  Widget build(BuildContext context) {
    final icon = app.icon;

    return Opacity(
      opacity: app.disabled || !app.installed ? .55 : 1,
      child: SizedBox.square(
        dimension: size,
        child: icon == null
            ? _placeholder()
            : Image.memory(
                icon,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => _placeholder(),
              ),
      ),
    );
  }
}
