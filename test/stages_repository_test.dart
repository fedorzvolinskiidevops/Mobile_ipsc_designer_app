import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_ipsc_designer_app/core/models/stage.dart';
import 'package:mobile_ipsc_designer_app/core/models/stage_element.dart';
import 'package:mobile_ipsc_designer_app/features/stage_library/data/stages_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<LocalStagesRepository> _freshRepository() async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final prefs = await SharedPreferences.getInstance();
  return LocalStagesRepository(prefs);
}

void main() {
  test('Первый запуск засеивает 3 стейджа из облака', () async {
    final repository = await _freshRepository();
    final stages = await repository.listStages();

    expect(stages, hasLength(3));
    expect(stages.every((s) => s.title == 'Новый стейдж'), isTrue);
    expect(stages.map((s) => s.elements.length), everyElement(greaterThan(0)));
    expect(
      stages.any((s) => s.elements.any((e) => e.type == StageElementType.vbBarrier3)),
      isTrue,
    );
  });

  test('Seed засеивается один раз и сохраняет изменения между запусками', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();
    final repository = LocalStagesRepository(prefs);

    final seeded = await repository.listStages();
    final stage = seeded.first;
    await repository.saveStage(
      stage.copyWith(title: 'Изменённый'),
    );

    final repository2 = LocalStagesRepository(prefs);
    final reloaded = await repository2.listStages();
    expect(reloaded, hasLength(3));
    expect(reloaded.first.title, 'Изменённый');
    expect(
      reloaded.map((s) => s.id),
      contains(stage.id),
    );

    await repository2.deleteStage(stage.id);
    final afterDelete = await repository2.listStages();
    expect(afterDelete, hasLength(2));
    expect(afterDelete.map((s) => s.id), isNot(contains(stage.id)));
  });

  test('Сохранённый стейдж проходит полный цикл сериализации', () async {
    final repository = await _freshRepository();
    await repository.listStages();

    final element = StageElement(
      id: '11111111-1111-1111-1111-111111111111',
      type: StageElementType.popper,
      position: const Offset(1.5, 42.25),
      rotation: 33.5,
      pitch: -12,
      width: 0.35,
      height: 0.56,
    );
    final stage = Stage(
      id: '22222222-2222-2222-2222-222222222222',
      title: 'Тест-стейдж',
      elements: [element],
    );

    await repository.saveStage(stage);
    final stages = await repository.listStages();

    expect(stages, hasLength(4));
    final saved = stages.firstWhere((s) => s.id == stage.id);
    expect(saved.title, 'Тест-стейдж');
    expect(saved.elements, hasLength(1));
    final restored = saved.elements.single;
    expect(restored.id, element.id);
    expect(restored.type, StageElementType.popper);
    expect(restored.position, Offset(1.5, 42.25));
    expect(restored.rotation, 33.5);
    expect(restored.pitch, -12);
    expect(restored.width, 0.35);
    expect(restored.height, 0.56);
  });

  test('Старый стейдж с briefing/match_info в JSON читается без ошибок',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('stages.v1', '''
[
  {"id": "old-1", "title": "Старый", "elements": [], "briefing": {"exercise_kind": "Стандарт"}, "match_info": {"title": "Финал"}}
]
''');
    final repository = LocalStagesRepository(prefs);

    final stages = await repository.listStages();
    expect(stages, hasLength(1));
    expect(stages.single.title, 'Старый');
    expect(stages.single.elements, isEmpty);
  });

  test('Новый стейдж вставляется в начало списка', () async {
    final repository = await _freshRepository();
    await repository.listStages();

    final stage = Stage(
      id: '33333333-3333-3333-3333-333333333333',
      title: 'Свежий',
    );
    await repository.saveStage(stage);
    final stages = await repository.listStages();

    expect(stages.first.id, stage.id);
    expect(stages, hasLength(4));
  });
}
