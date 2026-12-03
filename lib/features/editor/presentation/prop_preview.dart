import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/models/prop_catalog.dart';
import '../../../core/models/stage_element.dart';

/// Мини-превью пропа в меню «Библиотека пропов»: силуэт по типу элемента
/// в масштабе, сохраняющем пропорции (width:height из StageElementType).
class PropPreview extends StatelessWidget {
  const PropPreview({super.key, required this.type, this.size = 40});

  final StageElementType type;
  final double size;

  @override
  Widget build(BuildContext context) {
    final aspect = type.width / type.height;
    final w = aspect >= 1 ? size : size * aspect;
    final h = aspect >= 1 ? size / aspect : size;
    return SizedBox(
      width: size,
      height: size,
      child: Center(
        child: CustomPaint(
          size: Size(w, h),
          painter: _PropPreviewPainter(type),
        ),
      ),
    );
  }
}

class _PropPreviewPainter extends CustomPainter {
  _PropPreviewPainter(this.type);

  final StageElementType type;

  @override
  void paint(Canvas canvas, Size size) {
    final fill = Paint()..color = type.color;
    final border = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..color = const Color(0xFF37474F);

    switch (type.archetype) {
      case PropArchetype.floorLine:
      case PropArchetype.floorDisc:
      case PropArchetype.stageFrame:
        final ground = Paint()..color = type.color.withValues(alpha: 0.55);
        canvas.drawRect(Offset.zero & size, ground);
        canvas.drawRect(Offset.zero & size, border);
        return;
      case PropArchetype.billboard:
        break;
    }

    switch (type) {
      case StageElementType.ipscStandart:
      case StageElementType.ipscMini:
      case StageElementType.ipscMikro:
      case StageElementType.nsIpsc:
      case StageElementType.nsIpscMini:
      case StageElementType.ipscStandartStack3:
      case StageElementType.ipscStandartStack2:
      case StageElementType.ipscMiniStack3:
      case StageElementType.ipscMiniStack2:
        _drawIpsc(canvas, size, fill, border);
      case StageElementType.popper:
      case StageElementType.miniPopper:
      case StageElementType.popperNs:
      case StageElementType.popperNsMini:
        _drawPopper(canvas, size, fill, border);
      case StageElementType.roundPlate:
      case StageElementType.roundPlateNs:
        _drawCirclePlate(canvas, size, fill, border);
      case StageElementType.squarePlate:
      case StageElementType.squarePlateNs:
        canvas.drawRect(Offset.zero & size, fill);
        canvas.drawRect(Offset.zero & size, border);
      case StageElementType.texasStar:
        _drawTexasStar(canvas, size, border);
      case StageElementType.moverTarget:
      case StageElementType.upDownTarget:
        _drawMover(canvas, size, fill, border);
      case StageElementType.vbBarrel:
      case StageElementType.vbBarrelOpen:
        _drawBarrel(canvas, size, fill, border);
      case StageElementType.vbPallet:
        _drawPallet(canvas, size, fill, border);
      case StageElementType.doorWindowSmall:
      case StageElementType.swingPlatform:
        _drawDoor(canvas, size, fill, border);
      case StageElementType.vbBarrier05:
      case StageElementType.vbBarrierSq05:
      case StageElementType.vbBarrier1:
      case StageElementType.vbBarrier2:
      case StageElementType.vbBarrier3:
        _drawBarrier(canvas, size, fill, border);
      case StageElementType.activatorPad:
        _drawPad(canvas, size, border);
      case StageElementType.faultLine:
      case StageElementType.stopTape:
      case StageElementType.dashedLine:
      case StageElementType.squareStage:
      case StageElementType.rectStage:
        canvas.drawRect(Offset.zero & size, fill);
        canvas.drawRect(Offset.zero & size, border);
    }
  }

  void _drawIpsc(Canvas canvas, Size size, Paint fill, Paint border) {
    final w = size.width;
    final h = size.height;
    final path = Path()
      ..moveTo(w * 0.5, 0)
      ..quadraticBezierTo(w * 0.98, h * 0.02, w * 0.94, h * 0.28)
      ..lineTo(w * 0.78, h * 0.40)
      ..lineTo(w * 0.78, h * 0.92)
      ..lineTo(w * 0.22, h * 0.92)
      ..lineTo(w * 0.22, h * 0.40)
      ..lineTo(w * 0.06, h * 0.28)
      ..quadraticBezierTo(w * 0.02, h * 0.02, w * 0.5, 0)
      ..close();
    canvas.drawPath(path, fill);
    canvas.drawPath(path, border);
  }

  void _drawPopper(Canvas canvas, Size size, Paint fill, Paint border) {
    final w = size.width;
    final h = size.height;
    final headRadius = w * 0.5;
    final headCenter = Offset(w * 0.5, headRadius);
    canvas.drawCircle(headCenter, headRadius, fill);
    canvas.drawCircle(headCenter, headRadius, border);
    final post = Rect.fromLTWH(w * 0.32, headRadius * 1.6, w * 0.36, h - headRadius * 1.6);
    canvas.drawRect(post, fill);
    canvas.drawRect(post, border);
    final base = Rect.fromLTWH(0, h - w * 0.16, w, w * 0.16);
    canvas.drawRect(base, fill);
    canvas.drawRect(base, border);
  }

  void _drawCirclePlate(Canvas canvas, Size size, Paint fill, Paint border) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2;
    canvas.drawCircle(center, radius, fill);
    canvas.drawCircle(center, radius, border);
  }

  void _drawTexasStar(Canvas canvas, Size size, Paint border) {
    final center = Offset(size.width / 2, size.height / 2);
    final outer = math.min(size.width, size.height) / 2;
    final inner = outer * 0.42;
    final path = Path();
    for (var i = 0; i < 5; i++) {
      final aOut = -math.pi / 2 + i * 2 * math.pi / 5;
      final aIn = aOut + math.pi / 5;
      final pOut = center + Offset(math.cos(aOut), math.sin(aOut)) * outer;
      final pIn = center + Offset(math.cos(aIn), math.sin(aIn)) * inner;
      if (i == 0) {
        path.moveTo(pOut.dx, pOut.dy);
      } else {
        path.lineTo(pOut.dx, pOut.dy);
      }
      path.lineTo(pIn.dx, pIn.dy);
    }
    path.close();
    canvas.drawCircle(center, outer, Paint()..color = const Color(0x3390A4AE));
    canvas.drawPath(path, border);
  }

  void _drawMover(Canvas canvas, Size size, Paint fill, Paint border) {
    final w = size.width;
    final h = size.height;
    final rail = Rect.fromLTWH(0, h * 0.12, w, h * 0.10);
    canvas.drawRect(rail, Paint()..color = const Color(0xFF607D8B));
    final plate = Rect.fromLTWH(w * 0.14, h * 0.30, w * 0.72, h * 0.62);
    canvas.drawRRect(
      RRect.fromRectAndRadius(plate, const Radius.circular(3)),
      fill,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(plate, const Radius.circular(3)),
      border,
    );
    final arrow = Paint()
      ..color = const Color(0xFF607D8B)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    final y = h * 0.17;
    final path = Path()
      ..moveTo(w * 0.06, y)
      ..lineTo(w * 0.18, y)
      ..moveTo(w * 0.82, y)
      ..lineTo(w * 0.94, y);
    canvas.drawPath(path, arrow);
  }

  void _drawBarrel(Canvas canvas, Size size, Paint fill, Paint border) {
    final w = size.width;
    final h = size.height;
    final body = Rect.fromLTWH(w * 0.08, 0, w * 0.84, h);
    canvas.drawRRect(
      RRect.fromRectAndRadius(body, Radius.circular(w * 0.2)),
      fill,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(body, Radius.circular(w * 0.2)),
      border,
    );
    final band = Paint()
      ..color = Colors.white.withValues(alpha: 0.7)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawLine(
      Offset(w * 0.08, h * 0.30),
      Offset(w * 0.92, h * 0.30),
      band,
    );
    canvas.drawLine(
      Offset(w * 0.08, h * 0.70),
      Offset(w * 0.92, h * 0.70),
      band,
    );
  }

  void _drawPallet(Canvas canvas, Size size, Paint fill, Paint border) {
    final w = size.width;
    final h = size.height;
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h * 0.55), fill);
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h * 0.55), border);
    final leg = Paint()..color = Color.lerp(type.color, Colors.black, 0.2)!;
    for (var i = 0; i < 3; i++) {
      final legRect = Rect.fromLTWH(w * (0.06 + i * 0.34), h * 0.55, w * 0.20, h * 0.45);
      canvas.drawRect(legRect, leg);
      canvas.drawRect(legRect, border);
    }
  }

  void _drawDoor(Canvas canvas, Size size, Paint fill, Paint border) {
    final w = size.width;
    final h = size.height;
    canvas.drawRect(Offset.zero & size, fill);
    canvas.drawRect(Offset.zero & size, border);
    final window = Rect.fromLTWH(w * 0.26, h * 0.22, w * 0.48, h * 0.30);
    canvas.drawRect(window, Paint()..color = Colors.white.withValues(alpha: 0.85));
    canvas.drawRect(window, border);
  }

  void _drawBarrier(Canvas canvas, Size size, Paint fill, Paint border) {
    final w = size.width;
    final h = size.height;
    final body = Rect.fromLTWH(0, h * 0.08, w, h * 0.84);
    canvas.drawRect(body, fill);
    canvas.drawRect(body, border);
    final leg = Rect.fromLTWH(w * 0.10, h * 0.08, w * 0.10, h * 0.92);
    final leg2 = Rect.fromLTWH(w * 0.80, h * 0.08, w * 0.10, h * 0.92);
    canvas.drawRect(leg, border);
    canvas.drawRect(leg2, border);
  }

  void _drawPad(Canvas canvas, Size size, Paint border) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2;
    canvas.drawOval(
      Rect.fromCenter(center: center, width: size.width, height: size.height),
      Paint()..color = type.color.withValues(alpha: 0.6),
    );
    canvas.drawOval(
      Rect.fromCenter(center: center, width: size.width, height: size.height),
      border,
    );
    canvas.drawCircle(center, radius * 0.35, border);
  }

  @override
  bool shouldRepaint(covariant _PropPreviewPainter oldDelegate) =>
      oldDelegate.type != type;
}
