import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_ipsc_designer_app/core/models/print_camera.dart';
import 'package:mobile_ipsc_designer_app/core/models/stage_element.dart';
import 'package:mobile_ipsc_designer_app/features/editor/presentation/editor_screen.dart';

void main() {
  testWidgets('visual: повёрнутые стены при печатной камере 10 м',
      (WidgetTester tester) async {
    final elements = <StageElement>[
      const StageElement(
        id: 'wall0',
        type: StageElementType.vbBarrier1,
        position: Offset(-4.0, 42.0),
        width: 1.0,
        height: 2.0,
        rotation: 0,
      ),
      const StageElement(
        id: 'wall45',
        type: StageElementType.vbBarrier1,
        position: Offset(0, 43.5),
        width: 1.0,
        height: 2.0,
        rotation: 45,
      ),
      const StageElement(
        id: 'wall90',
        type: StageElementType.vbBarrier1,
        position: Offset(4.0, 42.0),
        width: 1.0,
        height: 2.0,
        rotation: 90,
      ),
    ];

    await tester.runAsync(() async {
      const w = 2000;
      const h = 1250;
      final bounds = GalleryBounds.of(elements);
      final depth = PrintCamera.fitFocus(
        elements: elements,
        width: w.toDouble(),
        height: h.toDouble(),
        bounds: bounds,
      );
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      GalleryPainter3D(
        elements: elements,
        selectedId: null,
        cameraScale: 1.0,
        cameraOffset: ui.Offset.zero,
        cameraDepth: depth,
        cameraHeight: PrintCamera.camHeight,
        fitBounds: bounds,
      ).paint(canvas, ui.Size(w.toDouble(), h.toDouble()));
      final picture = recorder.endRecording();
      final image = await picture.toImage(w, h);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      final png = byteData!.buffer.asUint8List();
      final isCi = Platform.environment['CI'] != null;
      if (!isCi) {
        final out = File(
          '/mnt/c/Users/ThinkPro/AppData/Local/Temp/rufp/walls_rotated_check.png',
        );
        await out.writeAsBytes(png);
      }
      expect(png.length, greaterThan(10000));
    });
  });
}
