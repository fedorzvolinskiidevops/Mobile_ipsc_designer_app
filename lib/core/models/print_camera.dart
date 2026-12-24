import 'dart:math' as math;
import 'dart:ui' show Offset;

import 'prop_catalog.dart';
import 'stage_element.dart';

/// Печатная камера для экспорта: поднята высоко над уровнем глаз (10 м
/// против 1.7 м в редакторе), стоит по центру передней кромки галереи,
/// чтобы декорации читались сверху, как в брифингах Атлима. Подбирает
/// глубину фокуса так, чтобы все элементы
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
  static const double defaultWidth = 2000;
  static const double defaultHeight = 1250;
  static const double margin = 24;

  /// Множитель высоты печатной камеры для ракурса-«дрона»:
  /// 10 м · 0.6 = 6 м над полом, наклон вниз ~32° считает [printTilt].
  /// Низкий дрон даёт косой ракурс брифинга: у мишеней видны боковины,
  /// карточки крупнее, чем с 11 м. Стоит по центру, смотрит вдоль оси.
  static const double lift = 0.6;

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
  static double depthExtent(StageElement element) {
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
  /// [bounds] — прямоугольник галереи; база фокуса и клэмп считаются от
  /// его ближней кромки, поэтому компактный стейдж снимается ближе и
  /// крупнее, чем фиксированный коридор редактора.
  static double fitFocus({
    required List<StageElement> elements,
    double width = defaultWidth,
    double height = defaultHeight,
    GalleryBounds? bounds,
  }) {
    final b = bounds ?? GalleryBounds.of(elements);
    final horizonY = height * 0.14;
    final kv = (height * 0.96 - horizonY) * 2 / camHeight;
    final halfW = width / 2 - margin;
    final upperRoom = horizonY - margin;
    final lowerRoom = height * 0.96 - horizonY;

    var focus = b.nearEdge + kv * camHeight / lowerRoom;
    for (final element in elements) {
      final halfSpan =
          element.position.dx.abs() + element.width / 2 + 0.3;
      final yNear = element.position.dy +
          depthExtent(element) +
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
    return focus.clamp(b.nearEdge + 2.0, b.nearEdge + 12.0);
  }

  /// Поза печатной камеры-«дрона» по центру передней кромки галереи:
  /// камера на оси галереи (camX = 0, без рысканья), отъезжает на 0.6
  /// глубины галереи за ближнюю кромку, висит низко ([lift]·camHeight
  /// ≈ 6 м) и смотрит вниз под ~32°.
  static ({double standoff, double tiltDeg, double camX, double yawDeg})
      printTilt({
    required List<StageElement> elements,
    required GalleryBounds bounds,
    double width = defaultWidth,
    double height = defaultHeight,
  }) {
    final depth = bounds.nearEdge - bounds.farEdge;
    final standoff = math.max(1.0, depth * 0.4);
    const camX = 0.0;
    const yawDeg = 0.0;
    return (standoff: standoff, tiltDeg: 32.0, camX: camX, yawDeg: yawDeg);
  }

  /// Кадрирование дрона. Печатный снапшот ([keepFireLine] = false):
  /// со стейджем кадр строится только по элементам — все пропы влезают
  /// с полями, пол у линии огня уходит за нижний срез (крупность как в
  /// брифингах Атлима); пустой стейдж кадрируется по углам пола с
  /// обрезкой. Редакторский фит ([keepFireLine] = true) дополнительно
  /// держит ближнюю кромку пола (линию огня) в кадре.
  static ({double focal, double principal}) frame({
    required GalleryBounds bounds,
    required double standoff,
    required double camHeight,
    required double tiltDeg,
    required List<StageElement> elements,
    double camX = 0,
    double yawDeg = 0,
    double width = defaultWidth,
    double height = defaultHeight,
    bool keepFireLine = false,
    double margin = PrintCamera.margin,
  }) {
    final t = tiltDeg * math.pi / 180;
    final sinT = math.sin(t);
    final cosT = math.cos(t);
    final yaw = yawDeg * math.pi / 180;
    final sinW = math.sin(yaw);
    final cosW = math.cos(yaw);
    final camY = bounds.nearEdge + standoff;

    // (d, v, u) точки пола в системе взгляда: d — вдоль взгляда,
    // v — ниже оси (вниз на экране), u — вбок. Рысканье поворачивает
    // мир вокруг камеры на -yaw, наклон — на -tilt.
    (double, double, double) view(double x, double y, [double z = 0]) {
      final wx = x - camX;
      final wy = camY - y;
      final fw = wx * sinW + wy * cosW;
      final u = wx * cosW - wy * sinW;
      final d = fw * cosT - (z - camHeight) * sinT;
      final v = -fw * sinT - (z - camHeight) * cosT;
      return (d, v, u);
    }

    var rLow = -double.infinity;
    var rHigh = double.infinity;
    var maxUD = 0.0;

    void sampleVert(double x, double y, [double z = 0]) {
      final (d, v, _) = view(x, y, z);
      final r = v / d;
      rLow = math.max(rLow, r);
      rHigh = math.min(rHigh, r);
    }

    void sampleHorz(double x, double y, [double z = 0]) {
      final (d, _, u) = view(x, y, z);
      maxUD = math.max(maxUD, (u / d).abs());
    }

    void samplePoint(double x, double y, [double z = 0]) {
      sampleVert(x, y, z);
      sampleHorz(x, y, z);
    }

    // Пустой стейдж: кадр по углам пола. Печатный снапшот режет ближний
    // угол за нижней кромкой (1.06·h); редакторский фит держит линию
    // огня в кадре (нижние углы на h − margin).
    if (elements.isEmpty) {
      sampleVert(-bounds.halfWidth, bounds.nearEdge);
      sampleVert(bounds.halfWidth, bounds.nearEdge);
      sampleVert(-bounds.halfWidth, bounds.farEdge);
      sampleVert(bounds.halfWidth, bounds.farEdge);
      sampleHorz(-bounds.halfWidth, bounds.nearEdge);
      sampleHorz(bounds.halfWidth, bounds.nearEdge);
      sampleHorz(-bounds.halfWidth, bounds.farEdge);
      sampleHorz(bounds.halfWidth, bounds.farEdge);
      final double bottomAnchor;
      if (keepFireLine) {
        bottomAnchor = 1.0 - margin / height;
      } else {
        bottomAnchor = 1.06;
      }
      final kv = (height * bottomAnchor - height * 0.12) / (rLow - rHigh);
      final focal = kv.clamp(120.0, 4800.0);
      final principal = height * bottomAnchor - focal * rLow;
      return (focal: focal, principal: principal);
    }

    // Со стейджем: кадр строится ТОЛЬКО по элементам — все пропы
    // гарантированно влезают с полями по ширине и высоте; пол у линии
    // огня уходит за нижний срез (крупность как в брифингах Атлима).
    for (final element in elements) {
      final (hx, hy) = GalleryBounds.planExtents(element);
      final top = _topOf(element);
      for (final (sx, sy) in <(double, double)>[
        (element.position.dx - hx, element.position.dy - hy),
        (element.position.dx + hx, element.position.dy - hy),
        (element.position.dx - hx, element.position.dy + hy),
        (element.position.dx + hx, element.position.dy + hy),
      ]) {
        samplePoint(sx, sy);
        if (top > camHeight) {
          samplePoint(sx, sy, top);
        }
      }
    }
    if (keepFireLine) {
      sampleVert(-bounds.halfWidth, bounds.nearEdge);
      sampleVert(bounds.halfWidth, bounds.nearEdge);
    }
    final kvElem = (height - 2 * margin) / (rLow - rHigh);
    final kvWide = (width / 2 - margin) / maxUD;
    final focal = math.min(kvElem, kvWide).clamp(120.0, 4800.0);
    final principal = height - margin - focal * rLow;
    return (focal: focal, principal: principal);
  }

  /// Экранная точка пола (x, y) для заданной позы и оптики — зеркало
  /// проекции _Perspective.floorPoint. Используется фитом редактора,
  /// чтобы линия огня оставалась в кадре.
  static Offset projectFloorToScreen({
    required GalleryBounds bounds,
    required double standoff,
    required double camHeight,
    required double tiltDeg,
    required double camX,
    required double yawDeg,
    required double x,
    required double y,
    required double focal,
    required double principal,
    double width = defaultWidth,
    double height = defaultHeight,
  }) {
    final t = tiltDeg * math.pi / 180;
    final yaw = yawDeg * math.pi / 180;
    final camY = bounds.nearEdge + standoff;
    final wx = x - camX;
    final wy = camY - y;
    final fw = wx * math.sin(yaw) + wy * math.cos(yaw);
    final u = wx * math.cos(yaw) - wy * math.sin(yaw);
    final d = fw * math.cos(t) + camHeight * math.sin(t);
    final v = -fw * math.sin(t) + camHeight * math.cos(t);
    return Offset(
      width / 2 + focal * u / d,
      principal + focal * v / d,
    );
  }
}

/// Прямоугольник галереи на полу, вычисленный по фактической расстановке
/// элементов: печатный рендер строит по нему пол, валы, сетку и линию
/// огня, чтобы прямоугольный стейдж не терялся в фиксированном почти
/// квадратном коридоре редактора.
class GalleryBounds {
  const GalleryBounds({
    required this.halfWidth,
    required this.farEdge,
    required this.nearEdge,
  });

  /// Фиксированный коридор редактора: прежний вид холста и пустых стейджей.
  static const GalleryBounds fallback = GalleryBounds(
    halfWidth: 6,
    farEdge: 38.75,
    nearEdge: 50,
  );

  /// Половина ширины галереи в метрах (валы стоят на ±halfWidth).
  final double halfWidth;

  /// Дальняя кромка пола (за ней — земляной вал).
  final double farEdge;

  /// Ближняя кромка галереи: на ней рисуется линия огня.
  final double nearEdge;

  /// Шаг линий сетки глубины: метровые линии не успевают за компактными
  /// стейджами, там сетка реже.
  double get gridStep => nearEdge - farEdge >= 6 ? 1.0 : 2.0;

  /// Полуслед элемента на полу по мировым x/y с учётом поворота.
  /// Для объёмных пропов «высота» вертикальна, в плане остаётся только
  /// толщина ([PrintCamera.depthExtent]).
  static (double, double) planExtents(StageElement element) {
    final r = element.rotation * math.pi / 180;
    final c = math.cos(r).abs();
    final s = math.sin(r).abs();
    switch (element.type.archetype) {
      case PropArchetype.stageFrame:
        return (
          (c * element.width + s * element.height) / 2,
          (s * element.width + c * element.height) / 2,
        );
      case PropArchetype.floorDisc:
        return (element.width / 2, element.width / 2);
      case PropArchetype.floorLine:
        return (c * element.width / 2 + s * 0.15, s * element.width / 2 + c * 0.15);
      case PropArchetype.billboard:
        final dep = PrintCamera.depthExtent(element);
        return (c * element.width / 2 + s * dep, s * element.width / 2 + c * dep);
    }
  }

  factory GalleryBounds.of(List<StageElement> elements) {
    if (elements.isEmpty) {
      return fallback;
    }
    var minX = 0.0;
    var maxX = 0.0;
    var minY = 0.0;
    var maxY = 0.0;
    var first = true;
    for (final element in elements) {
      final (hx, hy) = planExtents(element);
      final l = element.position.dx - hx;
      final r = element.position.dx + hx;
      final t = element.position.dy - hy;
      final btm = element.position.dy + hy;
      if (first) {
        minX = l;
        maxX = r;
        minY = t;
        maxY = btm;
        first = false;
      } else {
        minX = math.min(minX, l);
        maxX = math.max(maxX, r);
        minY = math.min(minY, t);
        maxY = math.max(maxY, btm);
      }
    }
    return GalleryBounds(
      halfWidth: math.max(math.max(minX.abs(), maxX.abs()) + 0.9, 2.5),
      farEdge: minY - 0.9,
      nearEdge: maxY + 0.6,
    );
  }
}
