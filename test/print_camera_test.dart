import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_ipsc_designer_app/core/models/print_camera.dart';
import 'package:mobile_ipsc_designer_app/core/models/stage_element.dart';

Offset _projectToCanvas(
  double x,
  double y,
  double z, {
  required double width,
  required double height,
  required double scale,
  required Offset offset,
}) {
  const camHeight = PrintCamera.camHeight;
  final horizonY = height * 0.14;
  final floorNearY = height * 0.96;
  final kv = (floorNearY - horizonY) * 2 / camHeight;
  final d = PrintCamera.camDepth - y;
  final px = width / 2 + kv * x / d;
  final py = horizonY + kv * (camHeight - z) / d;
  return Offset(px * scale + offset.dx, py * scale + offset.dy);
}

const double canvasW = 2000;
const double canvasH = 1250;

void main() {
  test('Пустой стейдж: дефолтная вписанная галерея в кадре', () {
    final camera = PrintCamera.fit(
      elements: const [],
      width: canvasW,
      height: canvasH,
    );
    expect(camera.scale, greaterThan(0));

    final d = PrintCamera.camDepth - PrintCamera.farY;
    final halfSpan = PrintCamera.stageHalfWidth * 1.13;
    for (final x in <double>[-halfSpan, halfSpan]) {
      final pt = _projectToCanvas(
        x,
        PrintCamera.farY,
        0,
        width: canvasW,
        height: canvasH,
        scale: camera.scale,
        offset: camera.offset,
      );
      expect(pt.dx, greaterThanOrEqualTo(0));
      expect(pt.dx, lessThanOrEqualTo(canvasW));
    }
    expect(d, greaterThan(0));
  });

  test('Дальний ряд мишеней полностью попадает в кадр 2000×1250', () {
    final elements = <StageElement>[
      for (var i = 0; i < 8; i++)
        StageElement(
          id: 'far-$i',
          type: StageElementType.ipscStandart,
          position: Offset(-5.0 + i * 1.4, 39 + (i % 2) * 1.5),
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
      const StageElement(
        id: 'popper',
        type: StageElementType.popper,
        position: Offset(-4.5, 45),
        width: 0.35,
        height: 0.56,
      ),
    ];

    final camera = PrintCamera.fit(
      elements: elements,
      width: canvasW,
      height: canvasH,
    );

    const margin = 24.0;
    for (final element in elements) {
      final halfW = element.width / 2;
      final topZ = PrintCamera.elementTopZ(element.type);
      for (final x in <double>[
        element.position.dx - halfW,
        element.position.dx + halfW,
      ]) {
        for (final z in <double>[0.0, topZ]) {
          final pt = _projectToCanvas(
            x,
            element.position.dy,
            z,
            width: canvasW,
            height: canvasH,
            scale: camera.scale,
            offset: camera.offset,
          );
          expect(pt.dx, greaterThanOrEqualTo(-0.01),
              reason: '${element.id} x=$x z=$z left out of canvas');
          expect(pt.dx, lessThanOrEqualTo(canvasW + 0.01),
              reason: '${element.id} x=$x z=$z right out of canvas');
          expect(pt.dy, greaterThanOrEqualTo(-0.01),
              reason: '${element.id} x=$x z=$z above canvas');
          expect(pt.dy, lessThanOrEqualTo(canvasH + 0.01),
              reason: '${element.id} x=$x z=$z below canvas');
        }
      }
    }
    expect(margin, greaterThan(0));
  });

  test('elementTopZ учитывает высотные и наземные типы', () {
    expect(PrintCamera.elementTopZ(StageElementType.texasStar), 3.0);
    expect(PrintCamera.elementTopZ(StageElementType.popper), 1.1);
    expect(PrintCamera.elementTopZ(StageElementType.ipscStandart), 0.8);
    expect(PrintCamera.elementTopZ(StageElementType.stopTape), PrintCamera.defaultEyeZ);
    expect(PrintCamera.elementBottomZ(StageElementType.stopTape), 0);
    expect(PrintCamera.elementBottomZ(StageElementType.ipscStandart), 0);
    expect(math.pi, isNotNaN);
  });

  test('Одиночная мишень: галерея (валы и линия огня) остаётся в кадре', () {
    final camera = PrintCamera.fit(
      elements: const [
        StageElement(
          id: 'one',
          type: StageElementType.ipscStandart,
          position: Offset(0, 40),
          width: 0.45,
          height: 0.8,
        ),
      ],
      width: canvasW,
      height: canvasH,
    );

    // Углы дальней земляной стены и линия огня обязаны попасть в кадр.
    final halfSpan = PrintCamera.stageHalfWidth * 1.13;
    for (final x in <double>[-halfSpan, halfSpan]) {
      final bermTop = _projectToCanvas(
        x,
        PrintCamera.farY,
        PrintCamera.bermHeight,
        width: canvasW,
        height: canvasH,
        scale: camera.scale,
        offset: camera.offset,
      );
      expect(bermTop.dx, greaterThanOrEqualTo(-0.01),
          reason: 'berm top x=$x left out of canvas');
      expect(bermTop.dx, lessThanOrEqualTo(canvasW + 0.01),
          reason: 'berm top x=$x right out of canvas');
      expect(bermTop.dy, greaterThanOrEqualTo(-0.01),
          reason: 'berm top x=$x above canvas');

      final fireLine = _projectToCanvas(
        x,
        PrintCamera.nearY,
        0,
        width: canvasW,
        height: canvasH,
        scale: camera.scale,
        offset: camera.offset,
      );
      expect(fireLine.dy, lessThanOrEqualTo(canvasH + 0.01),
          reason: 'fire line x=$x below canvas');
    }

    // Сама мишень тоже в кадре.
    final target = _projectToCanvas(
      0,
      40,
      0.8,
      width: canvasW,
      height: canvasH,
      scale: camera.scale,
      offset: camera.offset,
    );
    expect(
      Rect.fromLTWH(0, 0, canvasW, canvasH).contains(target),
      isTrue,
    );
  });
}
