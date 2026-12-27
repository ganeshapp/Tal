import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Tal's colours. They are read through the getters below, so a widget picks
/// up a change of appearance when it is rebuilt.
class Palette {
  final Brightness brightness;
  final Color paper, surface, ink, muted, forest, onForest, sage, line, rust;
  final Color good, bad;
  const Palette({
    required this.brightness,
    required this.paper,
    required this.surface,
    required this.ink,
    required this.muted,
    required this.forest,
    required this.onForest,
    required this.sage,
    required this.line,
    required this.rust,
    required this.good,
    required this.bad,
  });

  static const light = Palette(
    brightness: Brightness.light,
    paper: Color(0xFFF7F6F0),
    surface: Color(0xFFFFFFFF),
    ink: Color(0xFF263D32),
    muted: Color(0xFF687067),
    forest: Color(0xFF315C46),
    onForest: Color(0xFFFFFFFF),
    sage: Color(0xFFE3EADF),
    line: Color(0xFFDCE1D6),
    rust: Color(0xFFA0613F),
    good: Color(0xFF3E7D3A),
    bad: Color(0xFFB53A35),
  );
  static const dark = Palette(
    brightness: Brightness.dark,
    paper: Color(0xFF161A17),
    surface: Color(0xFF1F2521),
    ink: Color(0xFFE4E9E1),
    muted: Color(0xFF9AA59C),
    forest: Color(0xFF8FC4A3),
    onForest: Color(0xFF10201A),
    sage: Color(0xFF2B362F),
    line: Color(0xFF323B35),
    rust: Color(0xFFE0A27C),
    good: Color(0xFF85C97C),
    bad: Color(0xFFF08A80),
  );
}

Palette palette = Palette.light;
Color get paper => palette.paper;
Color get surface => palette.surface;
Color get ink => palette.ink;
Color get muted => palette.muted;

/// The accent. On a filled accent, text uses [onForest].
Color get forest => palette.forest;
Color get onForest => palette.onForest;
Color get sage => palette.sage;
Color get line => palette.line;
Color get rust => palette.rust;
Color get good => palette.good;
Color get bad => palette.bad;

ThemeData talTheme([Palette? colors]) {
  final c = colors ?? palette;
  final dark = c.brightness == Brightness.dark;
  return ThemeData(
    useMaterial3: true,
    fontFamily: 'Inter',
    brightness: c.brightness,
    scaffoldBackgroundColor: c.paper,
    colorScheme: ColorScheme.fromSeed(
      seedColor: const Color(0xFF315C46),
      brightness: c.brightness,
      surface: c.paper,
      primary: c.forest,
      onPrimary: c.onForest,
      onSurface: c.ink,
      onSurfaceVariant: c.muted,
      secondaryContainer: c.sage,
      onSecondaryContainer: c.ink,
      outline: c.line,
      outlineVariant: c.line,
      error: c.bad,
    ),
    textTheme: TextTheme(
      displayLarge: TextStyle(
        fontFamily: 'Lora',
        fontSize: 48,
        height: 1.15,
        color: c.ink,
      ),
      headlineLarge: TextStyle(
        fontFamily: 'Lora',
        fontSize: 34,
        height: 1.2,
        color: c.ink,
      ),
      headlineMedium: TextStyle(
        fontFamily: 'Lora',
        fontSize: 28,
        height: 1.25,
        color: c.ink,
      ),
      titleLarge: TextStyle(fontFamily: 'Inter', fontSize: 20, color: c.ink),
      titleMedium: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: c.ink,
      ),
      bodyLarge: TextStyle(fontSize: 15, height: 1.6, color: c.ink),
      bodyMedium: TextStyle(fontSize: 13, height: 1.6, color: c.ink),
      bodySmall: TextStyle(fontSize: 11, height: 1.5, color: c.muted),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: c.paper,
      foregroundColor: c.ink,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      systemOverlayStyle: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
        statusBarBrightness: c.brightness,
        systemNavigationBarColor: c.paper,
        systemNavigationBarIconBrightness:
            dark ? Brightness.light : Brightness.dark,
      ),
    ),
    cardTheme: CardTheme(
      color: c.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: c.line),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: c.forest,
        foregroundColor: c.onForest,
        minimumSize: const Size(0, 50),
        padding: const EdgeInsets.symmetric(horizontal: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(
          fontFamily: 'Inter',
          fontWeight: FontWeight.w600,
          fontSize: 14,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: c.ink,
        minimumSize: const Size(0, 46),
        side: BorderSide(color: c.line),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    dividerTheme: DividerThemeData(color: c.line, space: 1),
    chipTheme: ChipThemeData(
      backgroundColor: c.paper,
      selectedColor: c.sage,
      side: BorderSide(color: c.line),
      labelStyle: TextStyle(fontFamily: 'Inter', fontSize: 13, color: c.ink),
      secondaryLabelStyle: TextStyle(
        fontFamily: 'Inter',
        fontSize: 13,
        color: c.ink,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: c.paper,
      indicatorColor: c.sage,
      labelTextStyle: WidgetStateProperty.all(
        TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: c.ink),
      ),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: c.paper,
      indicatorColor: c.sage,
    ),
    dialogTheme: DialogTheme(
      backgroundColor: c.paper,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
  );
}

class Mark extends StatelessWidget {
  final double size;
  const Mark({super.key, this.size = 40});
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: const Color(0xFF315C46),
      borderRadius: BorderRadius.circular(size * .27),
    ),
    child: CustomPaint(painter: _MarkPainter()),
  );
}

class _MarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 48);
    final p =
        Paint()
          ..color = const Color(0xFFF3F1DD)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round;
    final path =
        Path()
          ..moveTo(14, 35)
          ..lineTo(34, 35)
          ..moveTo(16, 30)
          ..cubicTo(17, 24, 27, 25, 27, 18)
          ..lineTo(22, 21)
          ..lineTo(14, 21)
          ..lineTo(14, 17)
          ..lineTo(23, 10)
          ..lineTo(25, 6)
          ..lineTo(28, 11)
          ..cubicTo(36, 15, 36, 25, 32, 30)
          ..close();
    canvas.drawPath(path, p);
    canvas.drawCircle(
      const Offset(23, 15),
      1,
      Paint()..color = const Color(0xFFF3F1DD),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class Eyebrow extends StatelessWidget {
  final String text;
  final Color? color;
  const Eyebrow(this.text, {super.key, this.color});
  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    style: TextStyle(
      fontSize: 10,
      fontWeight: FontWeight.w600,
      letterSpacing: 1.8,
      color: color ?? muted,
    ),
  );
}

class Surface extends StatelessWidget {
  final Widget child;
  final Color? color;
  final EdgeInsets padding;
  const Surface({
    super.key,
    required this.child,
    this.color,
    this.padding = const EdgeInsets.all(16),
  });
  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: color ?? surface,
      border: Border.all(color: line),
      borderRadius: BorderRadius.circular(10),
    ),
    child: child,
  );
}

void toast(BuildContext context, String message) =>
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
