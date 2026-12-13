import 'dart:math' as math;

import 'prop_catalog.dart';
import 'stage_element.dart';

/// Печатная камера для экспорта: поднята высоко над уровнем глаз (10 м
/// против 1.7 м в редакторе), чтобы декорации читались сверху, как в
/// брифингах Атлима. Подбирает глубину фокуса так, чтобы все элементы
/// стейджа — включая
/// стартовые позиции у линии огня по краям — полностью попадали в кадр.
/// Перспектива остаётся честной: расширяется угол обзора, без 2D-масштаба.
class PrintCamera {
  PrintCamera._();

  /// Эталонная высота глаз: калибровка фокусного расстояния и дефолтная
  /// высота обычных элементов. Редакторский ракурс использует только её.
  static const double referenceCamHeight = 1.7;

  /// Высота печатной камеры над полом.
  static const double camHeight = 10.0;
  static const double defaultCamDepth = 52;
  static const double stageHalfWidth = 6;
  static const double farY = 38.75;
  static const double nearY = 50;
  static const double bermHeight = 2.5;
  static const double defaultWidth = 2000;
  static const double defaultHeight = 1250;
  static const double margin = 24;

  /// Верх «высотных» типов в метрах над полом (для проверки кадра по z).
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
    return referenceCamHeight;
  }

  static double _topOf(StageElement element) =>
      math.max(elementTopZ(element.type), element.height);

  /// Протяжённость элемента в глубину от центра к ближайшему краю.
  static double _depthExtent(StageElement element) {
    switch (element.type.archetype) {
      case PropArchetype.stageFrame:
      case PropArchetype.floorDisc:
        return element.height / 2;
      case PropArchetype.floorLine:
        final r = element.rotation * math.pi / 180;
        return (math.sin(r).abs() * element.width +
                math.cos(r).abs() * element.height) /
            2;
      case PropArchetype.billboard:
        return 0.35;
    }
  }

  /// Глубина фокуса, при которой каждый элемент влезает в кадр и по ширине,
  /// и по высоте: луч через самый дальний от центра край ближайшего угла
  /// элемента должен приходить не дальше половины кадра минус поля.
  /// Ближние боковые элементы (стартовые площадки у линии огня) отодвигают
  /// фокус назад — угол обзора становится шире, проекция остаётся честной.
  static double fitFocus({
    required List<StageElement> elements,
    double width = defaultWidth,
    double height = defaultHeight,
  }) {
    final horizonY = height * 0.14;
    final kv = (height * 0.96 - horizonY) * 2 / camHeight;
    final halfW = width / 2 - margin;
    final upperRoom = horizonY - margin;
    final lowerRoom = height * 0.96 - horizonY;

    var focus = nearY + kv * camHeight / lowerRoom;
    for (final element in elements) {
      final halfSpan =
          element.position.dx.abs() + element.width / 2 + 0.3;
      final yNear = element.position.dy +
          _depthExtent(element) +
          0.3;
      focus = math.max(
        focus,
        yNear + kv * halfSpan / halfW,
      );
      final top = _topOf(element);
      if (top > camHeight && upperRoom > 0) {
        focus = math.max(
          focus,
          element.position.dy + kv * (top - camHeight) / upperRoom,
        );
      }
    }
    return focus.clamp(nearY + 2.0, nearY + 12.0);
  }
}
