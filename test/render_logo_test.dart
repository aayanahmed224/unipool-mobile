// Renders the UniPool logo to PNG files used by the app icon, splash and
// notification icon. Run after changing lib/widgets/uni_logo.dart:
//
//   flutter test test/render_logo_test.dart
//   dart run flutter_launcher_icons
//   dart run flutter_native_splash:create
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unipool/widgets/uni_logo.dart';

Future<void> _render(String path, int px, UniLogoPainter painter) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  painter.paint(canvas, Size(px.toDouble(), px.toDouble()));
  final image = await recorder.endRecording().toImage(px, px);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  final file = File(path)..createSync(recursive: true);
  file.writeAsBytesSync(bytes!.buffer.asUint8List());
}

void main() {
  test('render logo assets', () async {
    // Full app icon (legacy / iOS / in-app)
    await _render(
      'assets/images/logo.png',
      1024,
      UniLogoPainter(markScale: 0.86),
    );
    // Adaptive icon foreground: mark only, inside the 66% safe zone
    await _render(
      'assets/images/logo_foreground.png',
      1024,
      UniLogoPainter(withBackground: false, markScale: 0.6),
    );
    // Splash mark (Android 12 masks it to a circle, so keep it small)
    await _render(
      'assets/images/splash_mark.png',
      1152,
      // Sirf start ring: intro animation yahin se line draw karti hai
      UniLogoPainter(withBackground: false, markScale: 0.62, progress: 0),
    );
    // Notification status-bar icon: white silhouette on transparent
    await _render(
      'android/app/src/main/res/drawable/ic_stat_unipool.png',
      96,
      UniLogoPainter(withBackground: false, mono: true, markScale: 0.95),
    );
  });
}
