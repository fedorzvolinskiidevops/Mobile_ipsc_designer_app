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

/// Брифинг упражнения в стиле брифингов Атлима. Все поля текстовые —
/// значения заполняются вручную и печатаются в PDF. Поля mas* описывают
/// отдельный блок «Для карабина с ручным перезаряжением».
@immutable
class StageBriefing {
  const StageBriefing({
    this.exerciseCode = '',
    this.exerciseKind = '',
    this.minShots = '',
    this.maxPoints = '',
    this.targets = '',
    this.weaponPosition = '',
    this.startPosition = '',
    this.procedure = '',
    this.startSignal = '',
    this.safetyAngle = '',
    this.masMinShots = '',
    this.masMaxPoints = '',
    this.masScoringHits = '',
    this.masMaxPointsMas = '',
    this.scoringHits = '',
    this.rapidScoring = false,
  });

  final String exerciseCode;
  final String exerciseKind;
  final String minShots;
  final String maxPoints;
  final String targets;
  final String weaponPosition;
  final String startPosition;
  final String procedure;
  final String startSignal;
  final String safetyAngle;
  final String masMinShots;
  final String masMaxPoints;
  final String masScoringHits;
  final String masMaxPointsMas;
  final String scoringHits;
  final bool rapidScoring;

  static const StageBriefing empty = StageBriefing();

  factory StageBriefing.fromRow(Map<String, dynamic> row) {
    return StageBriefing(
      exerciseCode: row['exercise_code'] as String? ?? '',
      exerciseKind: row['exercise_kind'] as String? ?? '',
      minShots: row['min_shots'] as String? ?? '',
      maxPoints: row['max_points'] as String? ?? '',
      targets: row['targets'] as String? ?? '',
      weaponPosition: row['weapon_position'] as String? ?? '',
      startPosition: row['start_position'] as String? ?? '',
      procedure: row['procedure'] as String? ?? '',
      startSignal: row['start_signal'] as String? ?? '',
      safetyAngle: row['safety_angle'] as String? ?? '',
      masMinShots: row['mas_min_shots'] as String? ?? '',
      masMaxPoints: row['mas_max_points'] as String? ?? '',
      masScoringHits: row['mas_scoring_hits'] as String? ?? '',
      masMaxPointsMas: row['mas_max_points_mas'] as String? ?? '',
      scoringHits: row['scoring_hits'] as String? ?? '',
      rapidScoring: row['rapid_scoring'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toRow() {
    return <String, dynamic>{
      'exercise_code': exerciseCode,
      'exercise_kind': exerciseKind,
      'min_shots': minShots,
      'max_points': maxPoints,
      'targets': targets,
      'weapon_position': weaponPosition,
      'start_position': startPosition,
      'procedure': procedure,
      'start_signal': startSignal,
      'safety_angle': safetyAngle,
      'mas_min_shots': masMinShots,
      'mas_max_points': masMaxPoints,
      'mas_scoring_hits': masScoringHits,
      'mas_max_points_mas': masMaxPointsMas,
      'scoring_hits': scoringHits,
      'rapid_scoring': rapidScoring,
    };
  }

  bool get hasMasBlock =>
      masMinShots.isNotEmpty ||
      masMaxPoints.isNotEmpty ||
      masScoringHits.isNotEmpty ||
      masMaxPointsMas.isNotEmpty;

  StageBriefing copyWith({
    String? exerciseCode,
    String? exerciseKind,
    String? minShots,
    String? maxPoints,
    String? targets,
    String? weaponPosition,
    String? startPosition,
    String? procedure,
    String? startSignal,
    String? safetyAngle,
    String? masMinShots,
    String? masMaxPoints,
    String? masScoringHits,
    String? masMaxPointsMas,
    String? scoringHits,
    bool? rapidScoring,
  }) {
    return StageBriefing(
      exerciseCode: exerciseCode ?? this.exerciseCode,
      exerciseKind: exerciseKind ?? this.exerciseKind,
      minShots: minShots ?? this.minShots,
      maxPoints: maxPoints ?? this.maxPoints,
      targets: targets ?? this.targets,
      weaponPosition: weaponPosition ?? this.weaponPosition,
      startPosition: startPosition ?? this.startPosition,
      procedure: procedure ?? this.procedure,
      startSignal: startSignal ?? this.startSignal,
      safetyAngle: safetyAngle ?? this.safetyAngle,
      masMinShots: masMinShots ?? this.masMinShots,
      masMaxPoints: masMaxPoints ?? this.masMaxPoints,
      masScoringHits: masScoringHits ?? this.masScoringHits,
      masMaxPointsMas: masMaxPointsMas ?? this.masMaxPointsMas,
      scoringHits: scoringHits ?? this.scoringHits,
      rapidScoring: rapidScoring ?? this.rapidScoring,
    );
  }
}

/// Данные матча для колонтитулов PDF-брифинга (название, даты, город).
@immutable
class MatchInfo {
  const MatchInfo({
    this.title = '',
    this.dates = '',
    this.city = '',
  });

  final String title;
  final String dates;
  final String city;

  bool get isEmpty => title.isEmpty && dates.isEmpty && city.isEmpty;

  factory MatchInfo.fromRow(Map<String, dynamic> row) {
    return MatchInfo(
      title: row['title'] as String? ?? '',
      dates: row['dates'] as String? ?? '',
      city: row['city'] as String? ?? '',
    );
  }

  Map<String, dynamic> toRow() {
    return <String, dynamic>{
      'title': title,
      'dates': dates,
      'city': city,
    };
  }

  MatchInfo copyWith({
    String? title,
    String? dates,
    String? city,
  }) {
    return MatchInfo(
      title: title ?? this.title,
      dates: dates ?? this.dates,
      city: city ?? this.city,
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
    this.matchInfo = const MatchInfo(),
  });

  final String id;
  final String title;
  final List<StageElement> elements;
  final StageBriefing briefing;
  final MatchInfo matchInfo;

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
      matchInfo: stageRow['match_info'] is Map<String, dynamic>
          ? MatchInfo.fromRow(stageRow['match_info'] as Map<String, dynamic>)
          : MatchInfo(),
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
    MatchInfo? matchInfo,
  }) {
    return Stage(
      id: id ?? this.id,
      title: title ?? this.title,
      elements: elements ?? this.elements,
      briefing: briefing ?? this.briefing,
      matchInfo: matchInfo ?? this.matchInfo,
    );
  }
}
