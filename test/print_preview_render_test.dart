import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_ipsc_designer_app/core/models/print_camera.dart';
import 'package:mobile_ipsc_designer_app/core/models/stage.dart';
import 'package:mobile_ipsc_designer_app/core/models/stage_element.dart';
import 'package:mobile_ipsc_designer_app/core/services/stage_pdf_exporter.dart';
import 'package:mobile_ipsc_designer_app/features/editor/presentation/editor_screen.dart';

void main() {
  testWidgets('preview: демо-стейдж рендерится в PDF для ручной проверки',
      (WidgetTester tester) async {
    final elements = <StageElement>[
      for (var i = 0; i < 4; i++)
        StageElement(
          id: 'ipsc$i',
          type: StageElementType.ipscStandart,
          position: Offset(-4.2 + i * 2.8, 39.5 + (i % 2) * 1.2),
          width: 0.45,
          height: 0.8,
        ),
      const StageElement(
        id: 'mini1',
        type: StageElementType.ipscMini,
        position: Offset(-2.0, 42.5),
        width: 0.30,
        height: 0.55,
      ),
      const StageElement(
        id: 'mini2',
        type: StageElementType.ipscMini,
        position: Offset(2.2, 43.0),
        width: 0.30,
        height: 0.55,
      ),
      const StageElement(
        id: 'pop1',
        type: StageElementType.miniPopper,
        position: Offset(-3.4, 45.5),
        width: 0.175,
        height: 0.4,
      ),
      const StageElement(
        id: 'pop2',
        type: StageElementType.miniPopper,
        position: Offset(3.4, 45.5),
        width: 0.175,
        height: 0.4,
      ),
      const StageElement(
        id: 'popper',
        type: StageElementType.popper,
        position: Offset(0, 44.0),
        width: 0.35,
        height: 0.56,
      ),
      const StageElement(
        id: 'barrel',
        type: StageElementType.vbBarrel,
        position: Offset(-4.8, 46.5),
        width: 0.60,
        height: 0.90,
      ),
      const StageElement(
        id: 'wall',
        type: StageElementType.vbBarrier1,
        position: Offset(4.6, 41.0),
        width: 1.0,
        height: 2.0,
      ),
      const StageElement(
        id: 'fault',
        type: StageElementType.faultLine,
        position: Offset(0, 48.5),
        width: 3.0,
        height: 0.05,
      ),
    ];
    const briefing = StageBriefing(
      exerciseCode: 'C4',
      exerciseKind: 'Короткое',
      minShots: '16',
      maxPoints: '48',
      scoringHits: '13',
      targets: 'IPSC Standart 4, IPSC Mini 2, Поппер 3',
      weaponPosition: 'Оружие разряжено',
      startPosition: 'Стоя, руки опущены',
      procedure:
          'По сигналу поразить мишени в любом порядке, финальный выстрел — поппер',
      startSignal: 'Звуковой сигнал',
      safetyAngle: '180°',
      masMinShots: '10',
      masMaxPoints: '50',
      masScoringHits: '5',
      masMaxPointsMas: '45',
    );
    final stage = Stage(
      id: 'demo',
      title: 'Демо-стейдж v1.4.4',
      elements: elements,
      briefing: briefing,
      matchInfo: const MatchInfo(
        title: 'Финал Кубка России',
        dates: '11 — 16 Ноября 2026',
        city: 'г. Санкт-Петербург',
      ),
    );

    await tester.runAsync(() async {
      const w = 2000;
      const h = 1250;
      final depth = PrintCamera.fitFocus(
        elements: elements,
        width: w.toDouble(),
        height: h.toDouble(),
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
      ).paint(canvas, ui.Size(w.toDouble(), h.toDouble()));
      final picture = recorder.endRecording();
      final image = await picture.toImage(w, h);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      final png = byteData!.buffer.asUint8List();
      final font = await StagePdfExporter.loadTitleFont();
      final doc = StagePdfExporter.buildDocument(stage, png, font);
      final bytes = await doc.save();
      final isCi = Platform.environment['CI'] != null;
      if (!isCi) {
        final out = File('/tmp/ipsc-pdf-preview/stage-demo-v144.pdf');
        await out.create(recursive: true);
        await out.writeAsBytes(bytes);
        final outWin = File(
          '/mnt/c/Users/ThinkPro/AppData/Local/Temp/rufp/preview_stage.pdf',
        );
        await outWin.writeAsBytes(bytes);
      }
      expect(bytes.length, greaterThan(50000));
    });
  });
}
