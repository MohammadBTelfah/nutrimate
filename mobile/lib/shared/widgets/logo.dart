import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';

/// The NutriMate mark: a cream leaf with a forest-green midrib and a terracotta seed,
/// drawn in a unit square so it scales to any size.
class LogoMarkPainter extends CustomPainter {
  const LogoMarkPainter({this.leaf = AppColors.primary, this.vein = AppColors.secondary, this.seed = AppColors.accent});
  final Color leaf, vein, seed;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    canvas.save();
    canvas.translate((size.width - s) / 2, (size.height - s) / 2);
    canvas.scale(s);

    final leafPath = Path()
      ..moveTo(0.20, 0.80)
      ..cubicTo(0.14, 0.42, 0.40, 0.16, 0.82, 0.18)
      ..cubicTo(0.84, 0.60, 0.58, 0.86, 0.20, 0.80)
      ..close();
    canvas.drawPath(leafPath, Paint()..color = leaf);

    final stroke = Paint()
      ..color = vein
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    // Midrib, running past the leaf's base as a short stem.
    canvas.drawLine(const Offset(0.13, 0.87), const Offset(0.72, 0.28), stroke..strokeWidth = 0.045);
    // Paired side veins, angled toward the tip.
    stroke.strokeWidth = 0.028;
    for (final (x, len) in const [(0.39, 0.12), (0.53, 0.095)]) {
      final o = Offset(x, 1 - x);
      canvas.drawLine(o, o + const Offset(0.99, 0.14) * len, stroke);
      canvas.drawLine(o, o + const Offset(-0.14, -0.99) * len, stroke);
    }
    // Seed.
    canvas.drawCircle(const Offset(0.76, 0.76), 0.085, Paint()..color = seed);
    canvas.restore();
  }

  @override
  bool shouldRepaint(LogoMarkPainter old) => old.leaf != leaf || old.vein != vein || old.seed != seed;
}

/// The app icon: the mark on a rounded forest-green tile.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 120});
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: AppColors.secondary,
          borderRadius: BorderRadius.circular(size * 0.28),
          boxShadow: [BoxShadow(color: AppColors.secondary.withValues(alpha: 0.25), blurRadius: size * 0.2, offset: Offset(0, size * 0.08))],
        ),
        padding: EdgeInsets.all(size * 0.16),
        child: const CustomPaint(painter: LogoMarkPainter()),
      );
}
