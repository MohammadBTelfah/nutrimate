// Renders the brand PNGs from the logo painter: `flutter test tool/render_logo_test.dart`.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrimate/core/theme/app_colors.dart';
import 'package:nutrimate/shared/widgets/logo.dart';

Future<void> render(String path, int px, {Color? background, double inset = 0, double radius = 0}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final size = px.toDouble();
  if (background != null) {
    final r = RRect.fromRectAndRadius(Offset.zero & Size(size, size), Radius.circular(size * radius));
    canvas.drawRRect(r, Paint()..color = background);
  }
  canvas.translate(size * inset, size * inset);
  const LogoMarkPainter().paint(canvas, Size.square(size * (1 - 2 * inset)));
  final image = await recorder.endRecording().toImage(px, px);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  File(path)
    ..createSync(recursive: true)
    ..writeAsBytesSync(bytes!.buffer.asUint8List());
}

void main() {
  test('render brand images', () async {
    // Store/launcher icon: full-bleed square (platforms apply their own mask).
    await render('assets/brand/icon.png', 1024, background: AppColors.secondary, inset: 0.16);
    // Android adaptive icon foreground: mark kept inside the 66% safe zone.
    await render('assets/brand/icon_foreground.png', 1024, inset: 0.19);
    // Splash: mark on a rounded tile, transparent around it.
    await render('assets/brand/splash_logo.png', 768, background: AppColors.secondary, inset: 0.0, radius: 0.28);
    await render('assets/brand/preview.png', 512, background: AppColors.secondary, inset: 0.16, radius: 0.28);
  });
}
