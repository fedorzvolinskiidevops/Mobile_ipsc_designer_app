import 'dart:math' as math;
import 'dart:ui';

import 'prop_catalog.dart';
import 'stage_element.dart';

/// Печатная камера «от 1-го лица» для экспорта: проекция галереи,
/// независимая от пользовательского зума и панорамирования. Кадр всегда
/// содержит всю галерею (дальний вал во всю ширину) плюс все элементы.
class PrintCamera {
  PrintCamera._();

  static const double camHeight = 1.7;
  static const double camDepth = 52;
  static const double stageHalfWidth = 6;
  static const double farY = 38.75;
  static const double nearY = 50;
  static const double defaultEyeZ = 1.7;
  static const double bermHeight = 2.5;

  /// Верх «высотных» типов в метрах над полом (для bbox по z).
  static double elementTopZ(StageElementType type) {
    switch (type) {
      case StageElementType.texasStar:
        return 3.0;
      case StageElementType.swingPlatform:
        return 2.2;
      case StageElementType.popper:
      case StageElementType.popperNs:
        return 1.1;
      case StageElementType.upDownTarget:
        return 2.0;
      default:
        break;
    }
    if (type.archetype == PropArchetype.billboard) {
      return math.max(type.height, 0.6);
    }
    return defaultEyeZ;
  }

  /// Низ bbox по z: для наземной разметки — 0, иначе чуть выше пола.
  static double elementBottomZ(StageElementType type) {
    switch (type.archetype) {
      case PropArchetype.floorLine:
      case PropArchetype.floorDisc:
      case PropArchetype.stageFrame:
        return 0;
      case PropArchetype.billboard:
        return 0;
    }
  }

  /// Экранная проекция точки (x, y, z) при камере на глубине camDepth.
  static Offset _project(
    double x,
    double y,
    double z,
    double d, {
    required double kv,
    required double horizonY,
    required double width,
  }) {
    return Offset(width / 2 + kv * x / d, horizonY + kv * (camHeight - z) / d);
  }

  /// Вписывает в канвас [width]×[height] объединение bbox всей галереи
  /// (дальний вал: ширина stageHalfWidth × 1.13, высота bermHeight) и bbox
  /// всех элементов стейджа. Одиночная мишень больше не вызывает зум на
  /// себя — фон галереи остаётся в кадре, как в дефолтном виде редактора.
  static ({double scale, Offset offset}) fit({
    required List<StageElement> elements,
    required double width,
    required double height,
  }) {
    final horizonY = height * 0.14;
    final floorNearY = height * 0.96;
    final kv = (floorNearY - horizonY) * 2 / camHeight;

    final halfSpan = stageHalfWidth * 1.13;
    final corners = <List<double>>[
      <double>[-halfSpan, farY, 0],
      <double>[halfSpan, farY, 0],
      <double>[-halfSpan, farY, bermHeight],
      <double>[halfSpan, farY, bermHeight],
    ];
    for (final element in elements) {
      final halfW = element.width / 2;
      final x0 = element.position.dx - halfW;
      final x1 = element.position.dx + halfW;
      final y0 = (element.position.dy - halfW).clamp(farY, nearY);
      final y1 = (element.position.dy + halfW).clamp(farY, nearY);
      final z1 = math.max(elementTopZ(element.type), element.height);
      corners.addAll(<List<double>>[
        <double>[x0, y0, 0],
        <double>[x1, y0, 0],
        <double>[x0, y1, 0],
        <double>[x1, y1, 0],
        <double>[x0, y0, z1],
        <double>[x1, y0, z1],
        <double>[x0, y1, z1],
        <double>[x1, y1, z1],
      ]);
    }

    var minX = double.infinity;
    var maxX = double.negativeInfinity;
    var minY = double.infinity;
    var maxY = double.negativeInfinity;
    for (final corner in corners) {
      final pt = _project(
        corner[0],
        corner[1],
        corner[2],
        camDepth - corner[1],
        kv: kv,
        horizonY: horizonY,
        width: width,
      );
      minX = math.min(minX, pt.dx);
      maxX = math.max(maxX, pt.dx);
      minY = math.min(minY, pt.dy);
      maxY = math.max(maxY, pt.dy);
    }

    // Ближний край галереи (линия огня) учитывается только по вертикали:
    // по горизонтали пол у стрелка проектировался бы слишком широко и
    // сжимал весь кадр в узкую полосу.
    for (final x in <double>[-halfSpan, halfSpan]) {
      final pt = _project(
        x,
        nearY,
        0,
        camDepth - nearY,
        kv: kv,
        horizonY: horizonY,
        width: width,
      );
      minY = math.min(minY, pt.dy);
      maxY = math.max(maxY, pt.dy);
    }

    final bboxW = math.max(maxX - minX, 1.0);
    final bboxH = math.max(maxY - minY, 1.0);
    const margin = 24.0;
    final fitW = math.max(width - margin * 2, 1.0);
    final fitH = math.max(height - margin * 2, 1.0);
    final scale = math.min(fitW / bboxW, fitH / bboxH).clamp(0.05, 4.0);

    final centerX = (minX + maxX) / 2;
    final centerY = (minY + maxY) / 2;
    final offset = Offset(
      width / 2 - centerX * scale,
      height / 2 - centerY * scale,
    );
    return (scale: scale, offset: offset);
  }
}
