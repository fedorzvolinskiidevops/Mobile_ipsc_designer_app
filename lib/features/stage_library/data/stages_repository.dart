import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/models/stage.dart';
import 'seed_stages.dart';

abstract class StagesRepository {
  Future<List<Stage>> listStages();
  Future<void> saveStage(Stage stage);
  Future<void> deleteStage(String stageId);
}

/// Автономное хранилище стейджей на устройстве.
/// Данные живут в SharedPreferences (JSON), при первом запуске
/// засеиваются тремя стейджами, выгруженными из облака.
class LocalStagesRepository implements StagesRepository {
  LocalStagesRepository(this._prefs);

  static const String _storageKey = 'stages.v1';
  static const String _seededKey = 'stages.v1.seeded';

  final SharedPreferences _prefs;

  @override
  Future<List<Stage>> listStages() async {
    final raw = _prefs.getString(_storageKey);
    if (raw == null) {
      if (!(_prefs.getBool(_seededKey) ?? false)) {
        final stages = _stagesFromJson(kSeedStagesJson);
        await _write(stages);
        await _prefs.setBool(_seededKey, true);
        return stages;
      }
      return const <Stage>[];
    }
    return _stagesFromJson(raw);
  }

  @override
  Future<void> saveStage(Stage stage) async {
    final stages = List<Stage>.of(await listStages());
    final index = stages.indexWhere((s) => s.id == stage.id);
    if (index == -1) {
      stages.insert(0, stage);
    } else {
      stages[index] = stage;
    }
    await _write(stages);
  }

  @override
  Future<void> deleteStage(String stageId) async {
    final raw = _prefs.getString(_storageKey);
    if (raw == null) {
      return;
    }
    final stages = _stagesFromJson(raw)
        .where((s) => s.id != stageId)
        .toList(growable: false);
    await _write(stages);
  }

  Future<void> _write(List<Stage> stages) async {
    await _prefs.setString(
      _storageKey,
      jsonEncode(stages.map(_stageToJson).toList(growable: false)),
    );
  }

  static List<Stage> _stagesFromJson(String raw) {
    final rows = jsonDecode(raw) as List<dynamic>;
    return rows
        .whereType<Map<dynamic, dynamic>>()
        .map(Map<String, dynamic>.from)
        .map(_stageFromJson)
        .toList(growable: false);
  }

  static Map<String, dynamic> _stageToJson(Stage stage) {
    return <String, dynamic>{
      'id': stage.id,
      'title': stage.title,
      'briefing': stage.briefing.toRow(),
      if (!stage.matchInfo.isEmpty) 'match_info': stage.matchInfo.toRow(),
      'elements': <Map<String, dynamic>>[
        for (final entry in stage.elements.indexed)
          <String, dynamic>{
            ...entry.$2.toRow(stageId: stage.id, sortOrder: entry.$1)
              ..remove('stage_id'),
          },
      ],
    };
  }

  static Stage _stageFromJson(Map<String, dynamic> row) {
    return Stage.fromRows(
      row,
      (row['elements'] as List<dynamic>? ?? const <dynamic>[])
          .whereType<Map<dynamic, dynamic>>()
          .map(Map<String, dynamic>.from)
          .toList(),
    );
  }
}

class InMemoryStagesRepository implements StagesRepository {
  final List<Stage> _stages = <Stage>[];

  InMemoryStagesRepository();

  @override
  Future<List<Stage>> listStages() async =>
      List<Stage>.unmodifiable(_stages);

  @override
  Future<void> saveStage(Stage stage) async {
    final index = _stages.indexWhere((s) => s.id == stage.id);
    if (index == -1) {
      _stages.insert(0, stage);
    } else {
      _stages[index] = stage;
    }
  }

  @override
  Future<void> deleteStage(String stageId) async {
    _stages.removeWhere((s) => s.id == stageId);
  }
}
