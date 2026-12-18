import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_ipsc_designer_app/core/models/print_camera.dart';
import 'package:mobile_ipsc_designer_app/core/models/stage_element.dart';

/// Экранная точка пола (x, y) для дрона с заданной позой и кадром —
/// зеркально повторяет проекцию _Perspective/GalleryPainter3D.
Offset projectFloor({
  required GalleryBounds bounds,
  required double standoff,
  required double camHeight,
  required double tiltDeg,
  required double camX,
  required double yawDeg,
  required double focal,
  required double principal,
  required double x,
  required double y,
  double width = PrintCamera.defaultWidth,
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

void main() {
  test('printTilt ставит дрон по центру оси галереи без рысканья', () {
    final bounds = GalleryBounds.of(const []);
    final pose = PrintCamera.printTilt(elements: const [], bounds: bounds);
    expect(pose.camX, 0.0);
    expect(pose.yawDeg, 0.0);
    expect(pose.standoff, greaterThan(0));
    expect(pose.tiltDeg, 32.0);
  });

  test('frame держит крайние точки пола в вертикальных целях', () {
    final bounds = GalleryBounds.of(const []);
    final pose = PrintCamera.printTilt(elements: const [], bounds: bounds);
    final camHeight = PrintCamera.camHeight * PrintCamera.lift;
    final frame = PrintCamera.frame(
      bounds: bounds,
      standoff: pose.standoff,
      camHeight: camHeight,
      tiltDeg: pose.tiltDeg,
      elements: const [],
      camX: pose.camX,
      yawDeg: pose.yawDeg,
    );
    const h = PrintCamera.defaultHeight;
    Offset proj(double x, double y) => projectFloor(
          bounds: bounds,
          standoff: pose.standoff,
          camHeight: camHeight,
          tiltDeg: pose.tiltDeg,
          camX: pose.camX,
          yawDeg: pose.yawDeg,
          focal: frame.focal,
          principal: frame.principal,
          x: x,
          y: y,
        );
    // Анкеры калибровки: ближний угол пола уходит за нижний край кадра
    // (1.06). Верхний край у пустого стейджа может зажиматься шириной
    // коридора, поэтому допускаем предел прежнего кадра 0.25.
    final nearL = proj(-bounds.halfWidth, bounds.nearEdge);
    final nearR = proj(bounds.halfWidth, bounds.nearEdge);
    final farL = proj(-bounds.halfWidth, bounds.farEdge);
    final farR = proj(bounds.halfWidth, bounds.farEdge);
    final lowest = <double>[nearL.dy, nearR.dy, farL.dy, farR.dy]
        .reduce(math.max);
    final highest = <double>[nearL.dy, nearR.dy, farL.dy, farR.dy]
        .reduce(math.min);
    expect(lowest, closeTo(h * 1.06, 1.0));
    // Осевая камера: ближняя кромка симметрична — оба угла на одной
    // глубине, самый высокий луч пола не выше 0.25 кадра.
    expect(nearL.dy, closeTo(nearR.dy, 1.0));
    expect(highest, lessThanOrEqualTo(h * 0.25 + 1.0));
  });

  test('все углы пола и попперы влезают в кадр по ширине и высоте', () {
    const w = PrintCamera.defaultWidth;
    const h = PrintCamera.defaultHeight;
    final elements = <StageElement>[
      const StageElement(
        id: 'pad',
        type: StageElementType.activatorPad,
        position: Offset(-5.55, 48.5),
        width: 0.175,
        height: 0.125,
      ),
      const StageElement(
        id: 't1',
        type: StageElementType.ipscStandart,
        position: Offset(-4.2, 39.5),
        width: 0.45,
        height: 0.8,
      ),
      const StageElement(
        id: 'mp1',
        type: StageElementType.miniPopper,
        position: Offset(5.0, 46.0),
        width: 0.175,
        height: 0.4,
      ),
      const StageElement(
        id: 'mp2',
        type: StageElementType.miniPopper,
        position: Offset(-5.0, 44.0),
        width: 0.175,
        height: 0.4,
      ),
    ];
    final bounds = GalleryBounds.of(elements);
    final pose = PrintCamera.printTilt(elements: elements, bounds: bounds);
    final camHeight = PrintCamera.camHeight * PrintCamera.lift;
    final frame = PrintCamera.frame(
      bounds: bounds,
      standoff: pose.standoff,
      camHeight: camHeight,
      tiltDeg: pose.tiltDeg,
      elements: elements,
      camX: pose.camX,
      yawDeg: pose.yawDeg,
    );
    Offset proj(double x, double y) => projectFloor(
          bounds: bounds,
          standoff: pose.standoff,
          camHeight: camHeight,
          tiltDeg: pose.tiltDeg,
          camX: pose.camX,
          yawDeg: pose.yawDeg,
          focal: frame.focal,
          principal: frame.principal,
          x: x,
          y: y,
        );

    // Пол уходит за края кадра (кадр обрезает пол), но по вертикали
    // центр пола остаётся в разумных пределах.
    for (final (x, y) in <(double, double)>[
      (0, bounds.nearEdge),
      (0, bounds.farEdge),
    ]) {
      final pt = proj(x, y);
      expect(pt.dy, lessThanOrEqualTo(h * 1.10 + 1.0),
          reason: 'угол ($x, $y) уехал вниз: ${pt.dy}');
      expect(pt.dy, greaterThanOrEqualTo(h * 0.10 - 1.0),
          reason: 'угол ($x, $y) уехал вверх: ${pt.dy}');
    }
    // Все элементы стейджа влезают в кадр и по ширине, и по высоте.
    for (final e in elements) {
      final (hx, hy) = GalleryBounds.planExtents(e);
      for (final (sx, sy) in <(double, double)>[
        (e.position.dx - hx, e.position.dy - hy),
        (e.position.dx + hx, e.position.dy + hy),
      ]) {
        final pt = proj(sx, sy);
        expect(pt.dx, greaterThanOrEqualTo(PrintCamera.margin - 1.0),
            reason: 'элемент уехал влево: ${pt.dx}');
        expect(pt.dx, lessThanOrEqualTo(w - PrintCamera.margin + 1.0),
            reason: 'элемент уехал вправо: ${pt.dx}');
        expect(pt.dy, lessThanOrEqualTo(h * 0.98 + 1.0),
            reason: 'элемент уехал вниз: ${pt.dy}');
        expect(pt.dy, greaterThanOrEqualTo(h * 0.10 - 1.0),
            reason: 'элемент уехал вверх: ${pt.dy}');
      }
    }
  });

  test('compact stage focuses closer than fixed corridor', () {
    final compact = <StageElement>[
      const StageElement(
        id: 'w1',
        type: StageElementType.vbBarrier1,
        position: Offset(-2.0, 42.0),
        width: 1.0,
        height: 2.0,
        rotation: 90,
      ),
      const StageElement(
        id: 'w2',
        type: StageElementType.vbBarrier2,
        position: Offset(1.5, 45.0),
        width: 2.0,
        height: 2.0,
        rotation: 90,
      ),
    ];
    final bounds = GalleryBounds.of(compact);
    expect(bounds.farEdge, greaterThan(PrintCamera.farY));
    expect(bounds.nearEdge, lessThan(PrintCamera.nearY));
    expect(bounds.halfWidth, lessThan(PrintCamera.stageHalfWidth));
    expect(bounds.nearEdge - bounds.farEdge, lessThan(8));

    final pose = PrintCamera.printTilt(elements: compact, bounds: bounds);
    final poseFallback =
        PrintCamera.printTilt(elements: compact, bounds: GalleryBounds.fallback);
    expect(pose.standoff, lessThan(poseFallback.standoff));
    expect(pose.standoff, greaterThan(0));

    for (final e in compact) {
      final (hx, hy) = GalleryBounds.planExtents(e);
      expect(e.position.dx - hx, greaterThanOrEqualTo(-bounds.halfWidth));
      expect(e.position.dx + hx, lessThanOrEqualTo(bounds.halfWidth));
      expect(e.position.dy - hy, greaterThanOrEqualTo(bounds.farEdge));
      expect(e.position.dy + hy, lessThanOrEqualTo(bounds.nearEdge));
    }
  });

  test('empty stage falls back to editor corridor', () {
    final bounds = GalleryBounds.of(const []);
    expect(bounds.halfWidth, GalleryBounds.fallback.halfWidth);
    expect(bounds.farEdge, GalleryBounds.fallback.farEdge);
    expect(bounds.nearEdge, GalleryBounds.fallback.nearEdge);
  });
}
