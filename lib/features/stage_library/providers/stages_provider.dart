import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/models/stage.dart';
import '../data/stages_repository.dart';

final _sharedPreferencesProvider = FutureProvider<SharedPreferences>((ref) async {
  return SharedPreferences.getInstance();
});

final stagesRepositoryProvider = FutureProvider<StagesRepository>((ref) async {
  final prefs = await ref.watch(_sharedPreferencesProvider.future);
  return LocalStagesRepository(prefs);
});

final stagesProvider =
    AsyncNotifierProvider<StagesNotifier, List<Stage>>(StagesNotifier.new);

class StagesNotifier extends AsyncNotifier<List<Stage>> {
  @override
  Future<List<Stage>> build() async {
    final repository = await ref.watch(stagesRepositoryProvider.future);
    return repository.listStages();
  }

  Future<void> save(Stage stage) async {
    state = const AsyncValue<List<Stage>>.loading();
    try {
      final repository = await ref.read(stagesRepositoryProvider.future);
      await repository.saveStage(stage);
      final stages = await repository.listStages();
      state = AsyncValue<List<Stage>>.data(stages);
    } catch (error, stackTrace) {
      state = AsyncValue<List<Stage>>.error(error, stackTrace);
    }
  }

  Future<void> delete(String stageId) async {
    state = const AsyncValue<List<Stage>>.loading();
    try {
      final repository = await ref.read(stagesRepositoryProvider.future);
      await repository.deleteStage(stageId);
      final stages = await repository.listStages();
      state = AsyncValue<List<Stage>>.data(stages);
    } catch (error, stackTrace) {
      state = AsyncValue<List<Stage>>.error(error, stackTrace);
    }
  }
}
