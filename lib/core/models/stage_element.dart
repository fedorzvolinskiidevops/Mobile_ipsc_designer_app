import 'package:flutter/widgets.dart';

import 'prop_catalog.dart';

enum StageElementType {
  ipscStandart(PropCategory.ipscTargets, 'IPSC Standart', 0.45, 0.80, Color(0xFFFFFFFF)),
  ipscMini(PropCategory.ipscTargets, 'IPSC Mini', 0.30, 0.55, Color(0xFFFFFFFF)),
  nsIpsc(PropCategory.ipscTargets, 'NS IPSC', 0.45, 0.80, Color(0xFFD32F2F)),
  nsIpscMini(PropCategory.ipscTargets, 'NS IPSC Mini', 0.30, 0.55, Color(0xFFD32F2F)),
  ipscMikro(PropCategory.ipscTargets, 'IPSC Mikro', 0.15, 0.46, Color(0xFFFFFFFF)),
  ipscStandartStack3(PropCategory.ipscTargets, 'IPSC Standart ×3', 0.42, 0.65, Color(0xFFFFFFFF)),
  ipscStandartStack2(PropCategory.ipscTargets, 'IPSC Standart ×2', 0.42, 0.46, Color(0xFFFFFFFF)),
  ipscMiniStack3(PropCategory.ipscTargets, 'IPSC Mini ×3', 0.28, 0.46, Color(0xFFFFFFFF)),
  ipscMiniStack2(PropCategory.ipscTargets, 'IPSC Mini ×2', 0.28, 0.32, Color(0xFFFFFFFF)),
  popper(PropCategory.steel, 'Поппер', 0.35, 0.56, Color(0xFFFF9800)),
  miniPopper(PropCategory.steel, 'Мини-поппер', 0.175, 0.4, Color(0xFFFF9800)),
  popperNs(PropCategory.steel, 'Поппер NS', 0.35, 0.8, Color(0xFFD32F2F)),
  popperNsMini(PropCategory.steel, 'Мини-поппер NS', 0.175, 0.4, Color(0xFFD32F2F)),
  roundPlate(PropCategory.steel, 'Круглая тарелка', 0.30, 0.36, Color(0xFFCFD8DC)),
  texasStar(PropCategory.steel, 'Техасская звезда', 1.2, 1.2, Color(0xFFB0BEC5)),
  roundPlateNs(PropCategory.steel, 'Круглая тарелка NS', 0.30, 0.36, Color(0xFFD32F2F)),
  squarePlate(PropCategory.steel, 'Квадратная тарелка', 0.30, 0.36, Color(0xFFCFD8DC)),
  squarePlateNs(PropCategory.steel, 'Квадратная тарелка NS', 0.30, 0.36, Color(0xFFD32F2F)),
  activatorPad(PropCategory.markers, 'START', 0.175, 0.125, Color(0xFFD32F2F)),
  moverTarget(PropCategory.movers, 'Качающаяся мишень', 1.0, 1.0, Color(0xFFFFFFFF)),
  upDownTarget(PropCategory.movers, 'Up-Down', 0.90, 1.50, Color(0xFFFFFFFF)),
  vbBarrel(PropCategory.visualBarriers, 'Бочка', 0.60, 0.90, Color(0xFF2E5E96)),
  vbBarrelOpen(PropCategory.visualBarriers, 'Бочка открытая сверху', 0.60, 0.90, Color(0xFF2E5E96)),
  vbBarrier05(PropCategory.visualBarriers, 'Визуальный барьер 0,5×2 м', 0.50, 2.0, Color(0xFF16181D)),
  vbBarrierSq05(PropCategory.visualBarriers, 'Визуальный барьер 0,5×0,5 м', 0.50, 0.50, Color(0xFF16181D)),
  vbBarrier1(PropCategory.visualBarriers, 'Визуальный барьер 1×2 м', 1.0, 2.0, Color(0xFF16181D)),
  vbBarrier2(PropCategory.visualBarriers, 'Визуальный барьер 2×2 м', 2.0, 2.0, Color(0xFF16181D)),
  vbBarrier3(PropCategory.visualBarriers, 'Визуальный барьер 3×2 м', 3.0, 2.0, Color(0xFF16181D)),
  vbPallet(PropCategory.visualBarriers, 'Поддон', 1.20, 1.00, Color(0xFFC9A66B)),
  doorWindowSmall(PropCategory.visualBarriers, 'Декорация с окном', 1.0, 1.6, Color(0xFF252B36)),
  swingPlatform(PropCategory.visualBarriers, 'Качель', 0.80, 0.55, Color(0xFF23232A)),
  faultLine(PropCategory.markers, 'Жёлтая линия', 3.0, 0.05, Color(0xFFFFEB3B)),
  stopTape(PropCategory.markers, 'Красная линия', 1.5, 0.05, Color(0xFFE53935)),
  dashedLine(PropCategory.markers, 'Пунктирная линия', 1.5, 0.05, Color(0xFFEEEEEE)),
  squareStage(PropCategory.markers, 'Квадратный стейдж', 1.0, 1.0, Color(0xFFE53935)),
  rectStage(PropCategory.markers, 'Прямоугольный стейдж', 1.0, 3.0, Color(0xFFE53935));

  const StageElementType(
    this.category,
    this.label,
    this.width,
    this.height,
    this.color,
  );

  final PropCategory category;
  final String label;
  final double width;
  final double height;
  final Color color;

  Size get defaultSize => Size(width, height);

  PropArchetype get archetype {
    const floorLines = <StageElementType>{
      faultLine,
      stopTape,
      dashedLine,
    };
    const floorDiscs = <StageElementType>{
      activatorPad,
    };
    const stageFrames = <StageElementType>{
      squareStage,
      rectStage,
    };
    if (floorLines.contains(this)) {
      return PropArchetype.floorLine;
    }
    if (floorDiscs.contains(this)) {
      return PropArchetype.floorDisc;
    }
    if (stageFrames.contains(this)) {
      return PropArchetype.stageFrame;
    }
    return PropArchetype.billboard;
  }
}

@immutable
class StageElement {
  const StageElement({
    required this.id,
    required this.type,
    required this.position,
    this.rotation = 0,
    this.pitch = 0,
    this.width = 1,
    this.height = 1,
  });

  final String id;
  final StageElementType type;
  final Offset position;
  final double rotation;
  final double pitch;
  final double width;
  final double height;

  factory StageElement.fromRow(Map<String, dynamic> row) {
    return StageElement(
      id: row['id'] as String,
      type: StageElementType.values.byName(row['type'] as String),
      position: Offset(
        (row['position_x'] as num).toDouble(),
        (row['position_y'] as num).toDouble(),
      ),
      rotation: (row['rotation'] as num?)?.toDouble() ?? 0,
      pitch: (row['pitch'] as num?)?.toDouble() ?? 0,
      width: (row['width'] as num?)?.toDouble() ?? 1,
      height: (row['height'] as num?)?.toDouble() ?? 1,
    );
  }

  Map<String, dynamic> toRow({
    required String stageId,
    required int sortOrder,
  }) {
    return <String, dynamic>{
      'id': id,
      'stage_id': stageId,
      'type': type.name,
      'position_x': position.dx,
      'position_y': position.dy,
      'rotation': rotation,
      'pitch': pitch,
      'width': width,
      'height': height,
      'sort_order': sortOrder,
    };
  }

  Rect get bounds => Rect.fromCenter(
        center: position,
        width: width,
        height: height,
      );

  StageElement copyWith({
    String? id,
    StageElementType? type,
    Offset? position,
    double? rotation,
    double? pitch,
    double? width,
    double? height,
  }) {
    return StageElement(
      id: id ?? this.id,
      type: type ?? this.type,
      position: position ?? this.position,
      rotation: rotation ?? this.rotation,
      pitch: pitch ?? this.pitch,
      width: width ?? this.width,
      height: height ?? this.height,
    );
  }
}

const Set<PropCategory> targetPropCategories = <PropCategory>{
  PropCategory.ipscTargets,
  PropCategory.steel,
  PropCategory.movers,
};

String stageTargetsSummary(Iterable<StageElement> elements) {
  final counts = <String, int>{};
  for (final element in elements) {
    if (!targetPropCategories.contains(element.type.category)) {
      continue;
    }
    counts[element.type.label] = (counts[element.type.label] ?? 0) + 1;
  }
  return counts.entries
      .map((entry) => '${entry.key} ${entry.value}')
      .join(', ');
}

/// Суммарное число зачетных мишеней: все цели галереи, кроме NS / NO SHOOT.
int scoringHitsCount(Iterable<StageElement> elements) {
  var count = 0;
  for (final element in elements) {
    if (!targetPropCategories.contains(element.type.category)) {
      continue;
    }
    if (element.type.label.toUpperCase().contains('NS')) {
      continue;
    }
    count++;
  }
  return count;
}
