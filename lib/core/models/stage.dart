import 'package:flutter/widgets.dart';

import 'stage_element.dart';

const _rescaledDefaultTypes = <StageElementType>{
  StageElementType.popper,
  StageElementType.ipscMikro,
  StageElementType.activatorPad,
  StageElementType.upDownTarget,
  StageElementType.doorWindowSmall,
  StageElementType.ipscStandartStack3,
  StageElementType.ipscStandartStack2,
  StageElementType.ipscMiniStack3,
  StageElementType.ipscMiniStack2,
  StageElementType.swingPlatform,
};

StageElement _snapToCurrentDefault(StageElement element) {
  if (_rescaledDefaultTypes.contains(element.type)) {
    final size = element.type.defaultSize;
    return element.copyWith(width: size.width, height: size.height);
  }
  return element;
}

/// Брифинг упражнения: 9 фиксированных пунктов. Все поля текстовые —
/// значения заполняются вручную и печатаются во второй странице PDF.
@immutable
class StageBriefing {
  const StageBriefing({
    this.exerciseKind = '',
    this.minShots = '',
    this.maxPoints = '',
    this.targets = '',
    this.weaponPosition = '',
    this.startPosition = '',
    this.procedure = '',
    this.startSignal = '',
    this.safetyAngle = '',
  });

  final String exerciseKind;
  final String minShots;
  final String maxPoints;
  final String targets;
  final String weaponPosition;
  final String startPosition;
  final String procedure;
  final String startSignal;
  final String safetyAngle;

  static const StageBriefing empty = StageBriefing();

  factory StageBriefing.fromRow(Map<String, dynamic> row) {
    return StageBriefing(
      exerciseKind: row['exercise_kind'] as String? ?? '',
      minShots: row['min_shots'] as String? ?? '',
      maxPoints: row['max_points'] as String? ?? '',
      targets: row['targets'] as String? ?? '',
      weaponPosition: row['weapon_position'] as String? ?? '',
      startPosition: row['start_position'] as String? ?? '',
      procedure: row['procedure'] as String? ?? '',
      startSignal: row['start_signal'] as String? ?? '',
      safetyAngle: row['safety_angle'] as String? ?? '',
    );
  }

  Map<String, dynamic> toRow() {
    return <String, dynamic>{
      'exercise_kind': exerciseKind,
      'min_shots': minShots,
      'max_points': maxPoints,
      'targets': targets,
      'weapon_position': weaponPosition,
      'start_position': startPosition,
      'procedure': procedure,
      'start_signal': startSignal,
      'safety_angle': safetyAngle,
    };
  }

  StageBriefing copyWith({
    String? exerciseKind,
    String? minShots,
    String? maxPoints,
    String? targets,
    String? weaponPosition,
    String? startPosition,
    String? procedure,
    String? startSignal,
    String? safetyAngle,
  }) {
    return StageBriefing(
      exerciseKind: exerciseKind ?? this.exerciseKind,
      minShots: minShots ?? this.minShots,
      maxPoints: maxPoints ?? this.maxPoints,
      targets: targets ?? this.targets,
      weaponPosition: weaponPosition ?? this.weaponPosition,
      startPosition: startPosition ?? this.startPosition,
      procedure: procedure ?? this.procedure,
      startSignal: startSignal ?? this.startSignal,
      safetyAngle: safetyAngle ?? this.safetyAngle,
    );
  }
}

@immutable
class Stage {
  const Stage({
    required this.id,
    required this.title,
    this.elements = const <StageElement>[],
    this.briefing = StageBriefing.empty,
  });

  final String id;
  final String title;
  final List<StageElement> elements;
  final StageBriefing briefing;

  factory Stage.fromRows(
    Map<String, dynamic> stageRow,
    List<Map<String, dynamic>> elementRows,
  ) {
    return Stage(
      id: stageRow['id'] as String,
      title: stageRow['title'] as String,
      elements: elementRows
          .map(_elementFromRowOrNull)
          .whereType<StageElement>()
          .map(_snapToCurrentDefault)
          .toList(),
      briefing: StageBriefing.fromRow(
        stageRow['briefing'] is Map<String, dynamic>
            ? stageRow['briefing'] as Map<String, dynamic>
            : const <String, dynamic>{},
      ),
    );
  }

  static StageElement? _elementFromRowOrNull(Map<String, dynamic> row) {
    try {
      return StageElement.fromRow(row);
    } on ArgumentError {
      return null;
    }
  }

  Stage copyWith({
    String? id,
    String? title,
    List<StageElement>? elements,
    StageBriefing? briefing,
  }) {
    return Stage(
      id: id ?? this.id,
      title: title ?? this.title,
      elements: elements ?? this.elements,
      briefing: briefing ?? this.briefing,
    );
  }
}
