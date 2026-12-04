import 'dart:math' as math;

import 'package:flutter/material.dart';

const forest = Color(0xff102f28);
const pine = Color(0xff205545);
const gold = Color(0xffe6c980);
const ink = Color(0xff192e28);
const muted = Color(0xff50655c);
const paper = Color(0xfff6f4ec);
const line = Color(0xffe5e2d5);

ThemeData fajrTheme() {
  final base = ThemeData(
    colorScheme: ColorScheme.fromSeed(seedColor: pine).copyWith(
      primary: pine,
      onPrimary: Colors.white,
      surface: Colors.white,
      onSurface: ink,
    ),
    scaffoldBackgroundColor: paper,
    useMaterial3: true,
  );
  return base.copyWith(
    appBarTheme: const AppBarTheme(
      backgroundColor: paper,
      foregroundColor: ink,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      titleTextStyle: TextStyle(
        color: ink,
        fontSize: 20,
        fontWeight: FontWeight.w800,
      ),
    ),
    navigationBarTheme: const NavigationBarThemeData(
      backgroundColor: Colors.white,
      indicatorColor: Color(0xffdce9df),
      surfaceTintColor: Colors.transparent,
      height: 72,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 50),
        side: const BorderSide(color: line),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(
        borderSide: const BorderSide(color: line),
        borderRadius: BorderRadius.circular(15),
      ),
      enabledBorder: OutlineInputBorder(
        borderSide: const BorderSide(color: line),
        borderRadius: BorderRadius.circular(15),
      ),
    ),
  );
}

class FajrHero extends StatelessWidget {
  final String label, title, caption;
  final Widget? child;
  const FajrHero({
    super.key,
    required this.label,
    required this.title,
    required this.caption,
    this.child,
  });

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(26),
    child: DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [forest, pine],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
      ),
      child: CustomPaint(
        painter: const IslamicPattern(),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(width: 19, height: 2, color: gold),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      label,
                      style: const TextStyle(
                        color: gold,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 32,
                  height: 1.4,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                caption,
                style: const TextStyle(color: Color(0xffe2eee4), height: 1.6),
              ),
              if (child != null) ...[const SizedBox(height: 20), child!],
            ],
          ),
        ),
      ),
    ),
  );
}

class IslamicPattern extends CustomPainter {
  const IslamicPattern();

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = gold.withValues(alpha: .24)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final center = Offset(36, size.height * .54);
    for (final radius in [37.0, 63.0, 91.0, 122.0]) {
      final path = Path();
      for (var point = 0; point < 16; point++) {
        final angle = point * math.pi / 8 - math.pi / 2;
        final distance = point.isEven ? radius : radius * .77;
        final position =
            center + Offset(math.cos(angle), math.sin(angle)) * distance;
        if (point == 0) {
          path.moveTo(position.dx, position.dy);
        } else {
          path.lineTo(position.dx, position.dy);
        }
      }
      canvas.drawPath(path..close(), stroke);
    }
    final arch = Path()
      ..moveTo(size.width - 3, size.height)
      ..lineTo(size.width - 3, 104)
      ..quadraticBezierTo(size.width - 3, 38, size.width * .76, 11)
      ..quadraticBezierTo(size.width * .52, 38, size.width * .52, 103);
    canvas.drawPath(arch, stroke..color = gold.withValues(alpha: .11));
  }

  @override
  bool shouldRepaint(IslamicPattern oldDelegate) => false;
}

class Surface extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  const Surface(
    this.child, {
    super.key,
    this.padding = const EdgeInsets.all(16),
  });

  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(color: line),
      borderRadius: BorderRadius.circular(18),
    ),
    child: child,
  );
}

class SectionTitle extends StatelessWidget {
  final String title;
  const SectionTitle(this.title, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 6, bottom: 10),
    child: Text(
      title,
      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 19),
    ),
  );
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title, body;
  const EmptyState(this.icon, this.title, this.body, {super.key});

  @override
  Widget build(BuildContext context) => Surface(
    Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        children: [
          Icon(icon, size: 31, color: pine),
          const SizedBox(height: 8),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            body,
            textAlign: TextAlign.center,
            style: const TextStyle(color: muted),
          ),
        ],
      ),
    ),
  );
}
