import 'dart:math' as math;
import 'dart:ui';

import '../../../core/models/prop_catalog.dart';
import '../../../core/models/stage_element.dart';

/// Положение камеры от 1-го лица в координатах галереи:
/// x — вправо, y — глубина (49 — линия огня, 38.75 — дальний вал).
class SimCamera {
  SimCamera({
    this.x = 0,
    this.y = 49,
    this.yawDeg = 0,
  });

  double x;
  double y;
  double yawDeg;

  void reset() {
    x = 0;
    y = 49;
    yawDeg = 0;
  }
}

/// Состояние поражённости мишени в симуляторе.
class TargetState {
  int hits = 0;
}

/// Результат выстрела: поражённый элемент и точка попадания в мире.
class SimShotResult {
  const SimShotResult(this.element, this.point, this.z);

  final StageElement element;
  final Offset point;
  final double z;
}

/// Логика симулятора от 1-го лица: проекция, движение, попадания.
class SimulatorEngine {
  SimulatorEngine({SimCamera? camera}) : camera = camera ?? SimCamera();

  static const double eyeZ = 1.7;
  static const double fovXDeg = 80;
  static const double nearD = 0.08;
  static const double halfWidth = 6;
  static const double farY = 38.75;
  static const double nearY = 50;
  static const double bermHeight = 2.5;
  static const double minX = -5.7;
  static const double maxX = 5.7;
  static const double minFloorY = 39.2;
  static const double maxFloorY = 49.6;
  static const double moveSpeed = 3.0;
  static const double turnSpeedDeg = 140;
  static const double solidHalfDepth = 0.35;
  static const double collisionMargin = 0.3;
  static const double spawnMargin = 0.7;

  final SimCamera camera;
  final Map<String, TargetState> states = <String, TargetState>{};
  List<StageElement> _solids = const <StageElement>[];

  double get _yawRad => camera.yawDeg * math.pi / 180;

  static bool isShootable(StageElement element) =>
      targetPropCategories.contains(element.type.category);

  static bool isSteel(StageElement element) =>
      element.type.category == PropCategory.steel;

  void resetStates(List<StageElement> elements) {
    states.clear();
    for (final element in elements) {
      if (isShootable(element)) {
        states[element.id] = TargetState();
      }
    }
    _solids = <StageElement>[
      for (final element in elements)
        if (element.type.category == PropCategory.visualBarriers &&
            element.type.archetype == PropArchetype.billboard)
          element,
    ];
  }

  /// Стартовая позиция камеры: метка START, иначе свободное место у линии огня.
  void spawnFor(List<StageElement> elements) {
    resetStates(elements);
    Offset? spawn;
    for (final e in elements) {
      if (e.type == StageElementType.activatorPad) {
        spawn = e.position;
        break;
      }
    }
    spawn ??= _findFreeSpot();
    camera.x = spawn.dx;
    camera.y = spawn.dy;
    camera.yawDeg = 0;
    clampToGallery();
  }

  Offset _findFreeSpot() {
    for (var y = 48.5; y >= 40.0; y -= 0.5) {
      for (final x in const <double>[0, -1.2, 1.2, -2.4, 2.4, -3.6, 3.6]) {
        if (isFreeAt(x, y)) {
          return Offset(x, y);
        }
      }
    }
    return const Offset(0, 48.5);
  }

  bool isFreeAt(double x, double y) {
    if (x < minX - 1e-9 || x > maxX + 1e-9) {
      return false;
    }
    if (y < minFloorY - 1e-9 || y > maxFloorY + 1e-9) {
      return false;
    }
    for (final e in _solids) {
      final rot = e.rotation * math.pi / 180;
      final cs = math.cos(rot).abs();
      final sn = math.sin(rot).abs();
      final hw = cs * e.width / 2 + sn * solidHalfDepth;
      final hh = sn * e.width / 2 + cs * solidHalfDepth;
      if (x > e.position.dx - hw - spawnMargin &&
          x < e.position.dx + hw + spawnMargin &&
          y > e.position.dy - hh - spawnMargin &&
          y < e.position.dy + hh + spawnMargin) {
        return false;
      }
    }
    return true;
  }

  bool isDefeated(StageElement element) =>
      (states[element.id]?.hits ?? 0) >= 1;

  int get defeatedCount =>
      states.values.where((state) => state.hits >= 1).length;

  bool allDefeated() {
    for (final state in states.values) {
      if (state.hits < 1) {
        return false;
      }
    }
    return true;
  }

  void move(double forward, double strafe, double dt) {
    final s = math.sin(_yawRad);
    final c = math.cos(_yawRad);
    var nx = camera.x + (forward * s + strafe * c) * moveSpeed * dt;
    var ny = camera.y + (-forward * c + strafe * s) * moveSpeed * dt;
    nx = nx.clamp(minX, maxX);
    ny = ny.clamp(minFloorY, maxFloorY);
    if (isFreeAt(nx, camera.y)) {
      camera.x = nx;
    }
    if (isFreeAt(camera.x, ny)) {
      camera.y = ny;
    }
  }

  void turn(double dir, double dt) {
    camera.yawDeg += dir * turnSpeedDeg * dt;
  }

  void clampToGallery() {
    camera.x = camera.x.clamp(minX, maxX);
    camera.y = camera.y.clamp(minFloorY, maxFloorY);
    if (!isFreeAt(camera.x, camera.y)) {
      camera.x = _findFreeSpot().dx;
      camera.y = _findFreeSpot().dy;
    }
  }

  /// Пространство камеры: (X вправо, D вперёд, H вверх относительно глаза).
  (double, double, double) toCameraSpace(double wx, double wy, double wz) {
    final dx = wx - camera.x;
    final dy = wy - camera.y;
    final s = math.sin(_yawRad);
    final c = math.cos(_yawRad);
    return (dx * c + dy * s, dx * s - dy * c, wz - eyeZ);
  }

  double focalLength(Size viewport) =>
      (viewport.width / 2) / math.tan(fovXDeg * math.pi / 360);

  Offset? project(double wx, double wy, double wz, Size viewport) {
    final cs = toCameraSpace(wx, wy, wz);
    final d = cs.$2;
    if (d <= nearD) {
      return null;
    }
    final f = focalLength(viewport);
    return Offset(
      viewport.width / 2 + f * cs.$1 / d,
      viewport.height / 2 - f * cs.$3 / d,
    );
  }

  /// Отсекает полигон (в пространстве камеры) ближней плоскостью D >= nearD.
  List<(double, double, double)> clipNear(
    List<(double, double, double)> poly,
  ) {
    final out = <(double, double, double)>[];
    for (var i = 0; i < poly.length; i++) {
      final a = poly[i];
      final b = poly[(i + 1) % poly.length];
      final aIn = a.$2 >= nearD;
      final bIn = b.$2 >= nearD;
      if (aIn) {
        out.add(a);
      }
      if (aIn != bIn) {
        final t = (nearD - a.$2) / (b.$2 - a.$2);
        out.add((
          a.$1 + (b.$1 - a.$1) * t,
          nearD,
          a.$3 + (b.$3 - a.$3) * t,
        ));
      }
    }
    return out;
  }

  /// Проекция полигона из мировых координат на экран; null — не видно.
  Path? projectPoly(
    List<(double, double, double)> world,
    Size viewport,
  ) {
    final clipped = clipNear(<(double, double, double)>[
      for (final p in world) toCameraSpace(p.$1, p.$2, p.$3),
    ]);
    if (clipped.length < 3) {
      return null;
    }
    final f = focalLength(viewport);
    final path = Path();
    for (var i = 0; i < clipped.length; i++) {
      final pt = Offset(
        viewport.width / 2 + f * clipped[i].$1 / clipped[i].$2,
        viewport.height / 2 - f * clipped[i].$3 / clipped[i].$2,
      );
      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
      } else {
        path.lineTo(pt.dx, pt.dy);
      }
    }
    path.close();
    return path;
  }

  /// Четыре угла вертикального щита (мишень/барьер) в мировых координатах.
  static List<(double, double, double)> billboardCorners(StageElement e) {
    final rot = e.rotation * math.pi / 180;
    final cs = math.cos(rot);
    final sn = math.sin(rot);
    final hw = e.width / 2;
    final cx = e.position.dx;
    final cy = e.position.dy;
    return <(double, double, double)>[
      (cx - cs * hw, cy - sn * hw, 0),
      (cx + cs * hw, cy + sn * hw, 0),
      (cx + cs * hw, cy + sn * hw, e.height),
      (cx - cs * hw, cy - sn * hw, e.height),
    ];
  }

  /// Прямоугольная разметка на полу (диск/площадка), повёрнутая по rotation.
  static List<(double, double, double)> rectFloorCorners(
    StageElement e, {
    double z = 0.01,
  }) {
    final rot = e.rotation * math.pi / 180;
    final cs = math.cos(rot);
    final sn = math.sin(rot);
    final hx = cs * e.width / 2;
    final hy = sn * e.width / 2;
    final px = -sn * e.height / 2;
    final py = cs * e.height / 2;
    final cx = e.position.dx;
    final cy = e.position.dy;
    return <(double, double, double)>[
      (cx - hx + px, cy - hy + py, z),
      (cx + hx + px, cy + hy + py, z),
      (cx + hx - px, cy + hy - py, z),
      (cx - hx - px, cy - hy - py, z),
    ];
  }

  /// Полоса на полу вдоль отрезка (для линий и сторон стейдж-рамки).
  static List<(double, double, double)> segmentQuad(
    Offset a,
    Offset b, {
    double thickness = 0.08,
    double z = 0.01,
  }) {
    final d = b - a;
    final len = d.distance;
    if (len == 0) {
      return const <(double, double, double)>[];
    }
    final ux = d.dx / len;
    final uy = d.dy / len;
    final px = -uy * thickness / 2;
    final py = ux * thickness / 2;
    return <(double, double, double)>[
      (a.dx + px, a.dy + py, z),
      (b.dx + px, b.dy + py, z),
      (b.dx - px, b.dy - py, z),
      (a.dx - px, a.dy - py, z),
    ];
  }

  /// Четыре стороны рамки стейджа (как в редакторе).
  static List<(Offset, Offset)> frameSegments(StageElement e) {
    final rot = e.rotation * math.pi / 180;
    final cs = math.cos(rot);
    final sn = math.sin(rot);
    final hw = e.width / 2;
    final hh = e.height / 2;
    final c = e.position;
    Offset p(double a, double b) =>
        c + Offset(a * cs - b * sn, a * sn + b * cs);
    return <(Offset, Offset)>[
      (p(-hw, -hh), p(hw, -hh)),
      (p(-hw, hh), p(hw, hh)),
      (p(-hw, -hh), p(-hw, hh)),
      (p(hw, -hh), p(hw, hh)),
    ];
  }

  /// Выстрел из точки экрана: ищет ближайшую поражаемую мишень на луче.
  SimShotResult? shootAt(
    Offset screenPoint,
    Size viewport,
    List<StageElement> elements,
  ) {
    final f = focalLength(viewport);
    if (f <= 0 || viewport.isEmpty) {
      return null;
    }
    final rayRight = (screenPoint.dx - viewport.width / 2) / f;
    final rayUp = (viewport.height / 2 - screenPoint.dy) / f;
    final s = math.sin(_yawRad);
    final c = math.cos(_yawRad);
    final dirX = s + rayRight * c;
    final dirY = -c + rayRight * s;
    StageElement? best;
    var bestT = double.infinity;
    var bx = 0.0;
    var by = 0.0;
    var bz = 0.0;
    for (final e in elements) {
      if (!isShootable(e)) {
        continue;
      }
      if (isSteel(e) && (states[e.id]?.hits ?? 0) >= 1) {
        continue;
      }
      final rot = e.rotation * math.pi / 180;
      final cs = math.cos(rot);
      final sn = math.sin(rot);
      final nX = -sn;
      final nY = cs;
      final denom = dirX * nX + dirY * nY;
      if (denom.abs() < 1e-9) {
        continue;
      }
      final ocX = e.position.dx - camera.x;
      final ocY = e.position.dy - camera.y;
      final t = (ocX * nX + ocY * nY) / denom;
      if (t <= 0 || t >= bestT) {
        continue;
      }
      final hx = camera.x + dirX * t;
      final hy = camera.y + dirY * t;
      final hz = eyeZ + rayUp * t;
      final along = (hx - e.position.dx) * cs + (hy - e.position.dy) * sn;
      if (along.abs() > e.width / 2) {
        continue;
      }
      if (hz < 0 || hz > e.height) {
        continue;
      }
      best = e;
      bestT = t;
      bx = hx;
      by = hy;
      bz = hz;
    }
    if (best == null) {
      return null;
    }
    return SimShotResult(best, Offset(bx, by), bz);
  }

  void registerHit(SimShotResult shot) {
    final state = states[shot.element.id];
    if (state == null) {
      return;
    }
    state.hits += 1;
  }
}
