import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_ipsc_designer_app/core/models/print_camera.dart';
import 'package:mobile_ipsc_designer_app/core/models/stage_element.dart';
import 'package:mobile_ipsc_designer_app/features/editor/presentation/editor_screen.dart';

const double canvasW = 2000;
const double canvasH = 1250;

void main() {
  testWidgets('E2E: дефолтная камера + пейнтер рендерит все мишени',
      (WidgetTester tester) async {
    final elements = <StageElement>[
      for (var i = 0; i < 8; i++)
        StageElement(
          id: 'e$i',
          type: StageElementType.ipscStandart,
          position: Offset(-5.0 + i * 1.7, 39 + (i % 2) * 1.5),
          width: 0.45,
          height: 0.8,
        ),
      const StageElement(
        id: 'texas',
        type: StageElementType.texasStar,
        position: Offset(0, 40),
        width: 1.2,
        height: 1.2,
      ),
    ];

    final depth = PrintCamera.fitFocus(
      elements: elements,
      width: canvasW,
      height: canvasH,
    );

    final painter = GalleryPainter3D(
      elements: elements,
      selectedId: null,
      cameraScale: 1.0,
      cameraOffset: Offset.zero,
      cameraDepth: depth,
    );

    await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      painter.paint(canvas, const ui.Size(canvasW, canvasH));
      final picture = recorder.endRecording();
      final image = await picture.toImage(canvasW.toInt(), canvasH.toInt());
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      final png = byteData!.buffer.asUint8List();
      expect(png.length, greaterThan(10000));
      await File('/tmp/print_e2e.png').writeAsBytes(png);
    });
  });
}
