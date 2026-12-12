import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';

import '../../../core/models/prop_catalog.dart';
import '../../../core/models/stage_element.dart';
import '../logic/simulator_engine.dart';

/// Рендер галереи от 1-го лица: пол, стены, дальний вал, элементы.
/// Элементы сортируются от дальних к ближним (painter's algorithm).
class SimulatorPainter extends CustomPainter {
  SimulatorPainter({
    required this.engine,
    required this.elements,
    required this.crosshair,
    this.hitFlash,
    this.previewScreenPoint,
  });

  final SimulatorEngine engine;
  final List<StageElement> elements;
  final bool crosshair;
  final Offset? hitFlash;
  final Offset? previewScreenPoint;

  @override
  void paint(Canvas canvas, Size size) {
    _drawBackdrop(canvas, size);
    _drawFloor(canvas, size);
    _drawSideWalls(canvas, size);
    _drawBackBerm(canvas, size);
    _drawElements(canvas, size);
    _drawHitFlash(canvas, size);
    if (crosshair) {
      _drawCrosshair(canvas, size);
    }
    if (previewScreenPoint != null) {
      _drawTapPreview(canvas, size);
    }
  }

  void _drawBackdrop(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFF87B7D9),
    );
  }

  void _drawFloor(Canvas canvas, Size size) {
    final quad = engine.projectPoly(<(double, double, double)>[
      (-SimulatorEngine.halfWidth, SimulatorEngine.farY, 0),
      (SimulatorEngine.halfWidth, SimulatorEngine.farY, 0),
      (SimulatorEngine.halfWidth, SimulatorEngine.nearY + 6, 0),
      (-SimulatorEngine.halfWidth, SimulatorEngine.nearY + 6, 0),
    ], size);
    if (quad != null) {
      canvas.drawPath(quad, Paint()..color = const Color(0xFF77814F));
    }
  }

  void _drawSideWalls(Canvas canvas, Size size) {
    final paint = Paint()..color = const Color(0xFF8A8F7B);
    for (final x in <double>[-SimulatorEngine.halfWidth, SimulatorEngine.halfWidth]) {
      final wall = engine.projectPoly(<(double, double, double)>[
        (x, SimulatorEngine.farY, 0),
        (x, SimulatorEngine.nearY + 6, 0),
        (x, SimulatorEngine.nearY + 6, 4),
        (x, SimulatorEngine.farY, 4),
      ], size);
      if (wall != null) {
        canvas.drawPath(wall, paint);
      }
    }
  }

  void _drawBackBerm(Canvas canvas, Size size) {
    final y = SimulatorEngine.farY;
    final earth = Paint()..color = const Color(0xFF9B7653);
    final wall = engine.projectPoly(<(double, double, double)>[
      (-SimulatorEngine.halfWidth, y, 0),
      (SimulatorEngine.halfWidth, y, 0),
      (SimulatorEngine.halfWidth, y - 0.35, SimulatorEngine.bermHeight),
      (-SimulatorEngine.halfWidth, y - 0.35, SimulatorEngine.bermHeight),
    ], size);
    if (wall != null) {
      canvas.drawPath(wall, earth);
    }
    final cap = engine.projectPoly(<(double, double, double)>[
      (-SimulatorEngine.halfWidth, y, SimulatorEngine.bermHeight),
      (SimulatorEngine.halfWidth, y, SimulatorEngine.bermHeight),
      (SimulatorEngine.halfWidth, y - 0.7, SimulatorEngine.bermHeight),
      (-SimulatorEngine.halfWidth, y - 0.7, SimulatorEngine.bermHeight),
    ], size);
    if (cap != null) {
      canvas.drawPath(
        cap,
        Paint()..color = const Color(0xFFB08D66),
      );
    }
  }

  /// Ключ сортировки: элементы дальше — рисуются раньше.
  double _depthKey(StageElement e) {
    final dx = e.position.dx - engine.camera.x;
    final dy = e.position.dy - engine.camera.y;
    return dx * dx + dy * dy;
  }

  void _drawElements(Canvas canvas, Size size) {
    final sorted = <StageElement>[...elements]..sort(
        (a, b) => _depthKey(b).compareTo(_depthKey(a)),
      );
    for (final e in sorted) {
      switch (e.type.archetype) {
        case PropArchetype.floorLine:
          _drawFloorLine(canvas, size, e);
        case PropArchetype.floorDisc:
          _drawFloorQuad(canvas, size, e, const Color(0xFFD32F2F));
        case PropArchetype.stageFrame:
          _drawStageFrame(canvas, size, e);
        case PropArchetype.billboard:
          _drawBillboard(canvas, size, e);
      }
    }
  }

  void _drawFloorLine(Canvas canvas, Size size, StageElement e) {
    final rot = e.rotation * math.pi / 180;
    final cs = math.cos(rot);
    final sn = math.sin(rot);
    final a = Offset(
      e.position.dx - cs * e.width / 2,
      e.position.dy - sn * e.width / 2,
    );
    final b = Offset(
      e.position.dx + cs * e.width / 2,
      e.position.dy + sn * e.width / 2,
    );
    Color color;
    switch (e.type) {
      case StageElementType.stopTape:
        color = const Color(0xFFE53935);
      case StageElementType.dashedLine:
        color = const Color(0xFFEEEEEE);
      default:
        color = const Color(0xFFFFEB3B);
    }
    final path = engine.projectPoly(
      SimulatorEngine.segmentQuad(a, b, thickness: math.max(e.height, 0.08)),
      size,
    );
    if (path != null) {
      canvas.drawPath(path, Paint()..color = color);
    }
  }

  void _drawFloorQuad(Canvas canvas, Size size, StageElement e, Color color) {
    final path = engine.projectPoly(
      SimulatorEngine.rectFloorCorners(e),
      size,
    );
    if (path != null) {
      canvas.drawPath(path, Paint()..color = color);
    }
  }

  void _drawStageFrame(Canvas canvas, Size size, StageElement e) {
    for (final seg in SimulatorEngine.frameSegments(e)) {
      final path = engine.projectPoly(
        SimulatorEngine.segmentQuad(seg.$1, seg.$2, thickness: 0.12),
        size,
      );
      if (path != null) {
        canvas.drawPath(path, Paint()..color = const Color(0xFFE53935));
      }
    }
  }

  void _drawBillboard(Canvas canvas, Size size, StageElement e) {
    final path = engine.projectPoly(
      SimulatorEngine.billboardCorners(e),
      size,
    );
    if (path == null) {
      return;
    }
    final defeated = engine.isDefeated(e);
    Color base;
    switch (e.type.category) {
      case PropCategory.steel:
        base = defeated
            ? const Color(0xFF9E9E9E)
            : (e.type == StageElementType.popper ||
                    e.type == StageElementType.miniPopper
                ? const Color(0xFFFF9800)
                : const Color(0xFFB0BEC5));
      case PropCategory.visualBarriers:
        base = e.type.color;
      case PropCategory.movers:
        base = const Color(0xFFE0E0E0);
      default:
        base = defeated ? const Color(0xFF616161) : const Color(0xFFFFFFFF);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = base
        ..style = PaintingStyle.fill,
    );
    final outline = Paint()
      ..color = Colors.black.withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.drawPath(path, outline);
  }

  void _drawHitFlash(Canvas canvas, Size size) {
    final flash = hitFlash;
    if (flash == null) {
      return;
    }
    canvas.drawCircle(
      flash,
      22,
      Paint()
        ..color = const Color(0xFFFFC107)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
    canvas.drawCircle(
      flash,
      6,
      Paint()..color = const Color(0xFFFFC107).withValues(alpha: 0.6),
    );
  }

  void _drawTapPreview(Canvas canvas, Size size) {
    final pt = previewScreenPoint!;
    canvas.drawCircle(
      pt,
      14,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.5)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  void _drawCrosshair(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.9)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    canvas.drawCircle(c, 4, paint);
    canvas.drawLine(c + const Offset(-10, 0), c + const Offset(-4, 0), paint);
    canvas.drawLine(c + const Offset(4, 0), c + const Offset(10, 0), paint);
    canvas.drawLine(c + const Offset(0, -10), c + const Offset(0, -4), paint);
    canvas.drawLine(c + const Offset(0, 4), c + const Offset(0, 10), paint);
  }

  @override
  bool shouldRepaint(covariant SimulatorPainter oldDelegate) => true;
}
