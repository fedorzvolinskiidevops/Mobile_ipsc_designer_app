import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_ipsc_designer_app/core/models/print_camera.dart';
import 'package:mobile_ipsc_designer_app/core/models/stage.dart';
import 'package:mobile_ipsc_designer_app/core/models/stage_element.dart';
import 'package:mobile_ipsc_designer_app/core/services/stage_pdf_exporter.dart';
import 'package:mobile_ipsc_designer_app/features/editor/presentation/editor_screen.dart';

void main() {
  testWidgets('local check: компактный стейдж v1.4.8 рендерится в PNG и PDF',
      (WidgetTester tester) async {
    final elements = <StageElement>[
      const StageElement(
        id: 'fault',
        type: StageElementType.faultLine,
        position: Offset(0, 40.0),
        width: 3.0,
        height: 0.05,
      ),
      const StageElement(
        id: 'pad',
        type: StageElementType.activatorPad,
        position: Offset(0, 40.0),
        width: 0.175,
        height: 0.125,
      ),
      const StageElement(
        id: 'wall0',
        type: StageElementType.vbBarrier1,
        position: Offset(-4.5, 42.0),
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
        position: Offset(4.5, 42.0),
        width: 1.0,
        height: 2.0,
        rotation: 90,
      ),
      const StageElement(
        id: 'wall2',
        type: StageElementType.vbBarrier2,
        position: Offset(4.0, 45.0),
        width: 2.0,
        height: 2.0,
        rotation: 15,
      ),
      const StageElement(
        id: 'wall05',
        type: StageElementType.vbBarrier05,
        position: Offset(-4.0, 44.5),
        width: 0.5,
        height: 2.0,
        rotation: -30,
      ),
      const StageElement(
        id: 'barrel',
        type: StageElementType.vbBarrel,
        position: Offset(-2.5, 45.0),
        width: 0.60,
        height: 0.90,
      ),
      const StageElement(
        id: 'doorwin',
        type: StageElementType.doorWindowSmall,
        position: Offset(2.5, 46.2),
        width: 1.0,
        height: 1.6,
        rotation: 60,
      ),
      const StageElement(
        id: 't1',
        type: StageElementType.ipscStandart,
        position: Offset(-3.6, 46.8),
        width: 0.45,
        height: 0.8,
      ),
      const StageElement(
        id: 't2',
        type: StageElementType.ipscStandart,
        position: Offset(-1.2, 46.6),
        width: 0.45,
        height: 0.8,
        rotation: 20,
      ),
      const StageElement(
        id: 't3',
        type: StageElementType.ipscStandart,
        position: Offset(1.2, 46.6),
        width: 0.45,
        height: 0.8,
        rotation: -15,
      ),
      const StageElement(
        id: 't4',
        type: StageElementType.ipscStandart,
        position: Offset(3.6, 46.8),
        width: 0.45,
        height: 0.8,
      ),
      const StageElement(
        id: 'mini1',
        type: StageElementType.ipscMini,
        position: Offset(-1.5, 44.5),
        width: 0.30,
        height: 0.55,
        rotation: 25,
      ),
      const StageElement(
        id: 'mini2',
        type: StageElementType.ipscMini,
        position: Offset(2.5, 44.0),
        width: 0.30,
        height: 0.55,
        rotation: -20,
      ),
      const StageElement(
        id: 'popper',
        type: StageElementType.popper,
        position: Offset(0, 47.5),
        width: 0.35,
        height: 0.56,
      ),
      const StageElement(
        id: 'mpop1',
        type: StageElementType.miniPopper,
        position: Offset(-4.2, 47.0),
        width: 0.175,
        height: 0.4,
      ),
      const StageElement(
        id: 'mpop2',
        type: StageElementType.miniPopper,
        position: Offset(4.2, 47.0),
        width: 0.175,
        height: 0.4,
      ),
      const StageElement(
        id: 'mpop3',
        type: StageElementType.miniPopper,
        position: Offset(2.0, 41.5),
        width: 0.175,
        height: 0.4,
      ),
      const StageElement(
        id: 'mpop4',
        type: StageElementType.miniPopper,
        position: Offset(-2.0, 41.0),
        width: 0.175,
        height: 0.4,
      ),
    ];
    const briefing = StageBriefing(
      exerciseCode: 'C4',
      exerciseKind: 'Короткое',
      minShots: '16',
      maxPoints: '48',
      scoringHits: '13',
      targets: 'IPSC Standart 4, IPSC Mini 2, Поппер 5',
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
      id: 'local-check',
      title: 'Локальная проверка v1.4.8',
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
      final bounds = GalleryBounds.of(elements);
      final tilt = PrintCamera.printTilt(
        elements: elements,
        bounds: bounds,
      );
      final camHeight = PrintCamera.camHeight * PrintCamera.lift;
      final frame = PrintCamera.frame(
        bounds: bounds,
        standoff: tilt.standoff,
        camHeight: camHeight,
        tiltDeg: tilt.tiltDeg,
        elements: elements,
        camX: tilt.camX,
        yawDeg: tilt.yawDeg,
      );
      debugPrint('bounds: halfWidth=${bounds.halfWidth} '
          'farEdge=${bounds.farEdge} nearEdge=${bounds.nearEdge}');
      debugPrint('tilt: standoff=${tilt.standoff} tiltDeg=${tilt.tiltDeg} '
          'camY=${bounds.nearEdge + tilt.standoff} camH=$camHeight '
          'focal=${frame.focal} principal=${frame.principal}');

      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      GalleryPainter3D(
        elements: elements,
        selectedId: null,
        cameraScale: 1.0,
        cameraOffset: ui.Offset.zero,
        cameraDepth: tilt.standoff,
        cameraHeight: camHeight,
        fitBounds: bounds,
        cameraTilt: tilt.tiltDeg,
        cameraY: bounds.nearEdge + tilt.standoff,
        cameraCamX: tilt.camX,
        cameraYawDeg: tilt.yawDeg,
        cameraFocal: frame.focal,
        cameraPrincipalY: frame.principal,
      ).paint(canvas, ui.Size(w.toDouble(), h.toDouble()));
      final picture = recorder.endRecording();
      final image = await picture.toImage(w, h);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      final png = byteData!.buffer.asUint8List();
      expect(png.length, greaterThan(10000));

      final font = await StagePdfExporter.loadTitleFont();
      final doc = StagePdfExporter.buildDocument(stage, png, font);
      final bytes = await doc.save();
      expect(bytes.length, greaterThan(50000));

      final isCi = Platform.environment['CI'] != null;
      if (!isCi) {
        await File(
          '/mnt/c/Users/ThinkPro/AppData/Local/Temp/rufp/local_check_tilt.png',
        ).writeAsBytes(png);
        await File(
          '/mnt/c/Users/ThinkPro/AppData/Local/Temp/rufp/local_check_tilt.pdf',
        ).writeAsBytes(bytes);
      }
    });
  });
}
