import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';

import 'package:mobile_ipsc_designer_app/core/models/stage_element.dart';
import 'package:mobile_ipsc_designer_app/features/simulator/logic/simulator_engine.dart';

StageElement _target(
  double x,
  double y, {
  StageElementType type = StageElementType.ipscStandart,
  double rotation = 0,
}) {
  final size = type.defaultSize;
  return StageElement(
    id: 't-$x-$y-$rotation',
    type: type,
    position: Offset(x, y),
    rotation: rotation,
    width: size.width,
    height: size.height,
  );
}

void main() {
  group('SimulatorEngine: движение', () {
    test('камера не выходит за стены и дальний вал', () {
      final engine = SimulatorEngine();
      for (var i = 0; i < 200; i++) {
        engine.move(1, 0, 1);
      }
      expect(engine.camera.x, inInclusiveRange(-5.7, 5.7));
      expect(engine.camera.y, inInclusiveRange(39.2, 49.6));
    });

    test('боковое движение тоже клэмпится', () {
      final engine = SimulatorEngine();
      for (var i = 0; i < 200; i++) {
        engine.move(0, 1, 1);
      }
      expect(engine.camera.x, inInclusiveRange(-5.7, 5.7));
      expect(engine.camera.y, inInclusiveRange(39.2, 49.6));
    });

    test('поворот и движение вперёд меняют позицию вдоль направления', () {
      final engine = SimulatorEngine();
      engine.camera.yawDeg = 90;
      final startY = engine.camera.y;
      engine.move(1, 0, 1);
      expect(engine.camera.x, greaterThan(0));
      expect(engine.camera.y, closeTo(startY, 1e-9));
    });

    test('камера не проходит сквозь визуальный барьер', () {
      final engine = SimulatorEngine();
      final barrier = _target(0, 45, type: StageElementType.vbBarrier1);
      engine.spawnFor([barrier]);
      expect(engine.camera.x, inInclusiveRange(-5.7, 5.7));
      expect(engine.camera.y, closeTo(48.5, 0.01));
      engine.camera.x = 0;
      engine.camera.y = 47;
      for (var i = 0; i < 50; i++) {
        engine.move(1, 0, 0.033);
      }
      expect(engine.camera.y, greaterThan(45.35));
      expect(engine.camera.y, lessThan(46.5));
      expect(engine.isFreeAt(engine.camera.x, engine.camera.y), isTrue);
    });
  });

  group('SimulatorEngine: спавн', () {
    test('спавн на свободном месте, если START не задан', () {
      final engine = SimulatorEngine();
      final barrier = _target(0, 48.5, type: StageElementType.vbBarrier3);
      engine.spawnFor([barrier]);
      expect(engine.isFreeAt(engine.camera.x, engine.camera.y), isTrue);
    });

    test('спавн на метке START, если она есть', () {
      final engine = SimulatorEngine();
      final start = _target(-2, 48, type: StageElementType.activatorPad);
      final barrier = _target(0, 48, type: StageElementType.vbBarrier1);
      engine.spawnFor([start, barrier]);
      expect(engine.camera.x, closeTo(-2, 0.01));
      expect(engine.camera.y, closeTo(48, 0.01));
    });
  });

  group('SimulatorEngine: проекция', () {
    test('точка перед камерой проецируется в вьюпорт', () {
      final engine = SimulatorEngine();
      final viewport = const Size(800, 600);
      final pt = engine.project(0, 20, 1.7, viewport);
      expect(pt, isNotNull);
      expect(pt!.dx, closeTo(viewport.width / 2, 1e-6));
    });

    test('точка за спиной не проецируется', () {
      final engine = SimulatorEngine();
      final pt = engine.project(0, 60, 1.7, const Size(800, 600));
      expect(pt, isNull);
    });

    test('полигон, пересекающий ближнюю плоскость, обрезается', () {
      final engine = SimulatorEngine();
      final poly = engine.clipNear(<(double, double, double)>[
        (-1, -1, 0),
        (1, -1, 0),
        (1, 5, 0),
        (-1, 5, 0),
      ]);
      for (final p in poly) {
        expect(p.$2, greaterThanOrEqualTo(SimulatorEngine.nearD));
      }
    });
  });

  group('SimulatorEngine: попадания', () {
    test('выстрел в центр мишени засчитывается', () {
      final engine = SimulatorEngine();
      final target = _target(0, 30);
      engine.resetStates([target]);
      final viewport = const Size(800, 600);
      final pt = engine.project(0, 30, 0.5, viewport)!;
      final shot = engine.shootAt(pt, viewport, [target]);
      expect(shot, isNotNull);
      expect(shot!.element.id, target.id);
      engine.registerHit(shot);
      expect(engine.isDefeated(target), isTrue);
      expect(engine.allDefeated(), isTrue);
    });

    test('выстрел мимо мишени не засчитывается', () {
      final engine = SimulatorEngine();
      final target = _target(0, 30);
      engine.resetStates([target]);
      final viewport = const Size(800, 600);
      final shot = engine.shootAt(
        Offset(viewport.width / 2 + 200, viewport.height / 2),
        viewport,
        [target],
      );
      expect(shot, isNull);
      expect(engine.isDefeated(target), isFalse);
    });

    test('выстрел выше мишени не засчитывается', () {
      final engine = SimulatorEngine();
      final target = _target(0, 30);
      engine.resetStates([target]);
      final viewport = const Size(800, 600);
      final groundPt = engine.project(0, 30, 0, viewport)!;
      final f = engine.focalLength(viewport);
      final missZ = SimulatorEngine.eyeZ + 5;
      final screenY = viewport.height / 2 - f * missZ / 30;
      expect(screenY, lessThan(groundPt.dy));
      final shot = engine.shootAt(
        Offset(groundPt.dx, screenY - 100),
        viewport,
        [target],
      );
      expect(shot, isNull);
    });

    test('учитывается поворот мишени', () {
      final engine = SimulatorEngine();
      final target = _target(-2, 30, rotation: 90);
      engine.resetStates([target]);
      final viewport = const Size(800, 600);
      final pt = engine.project(-2, 30, 0.5, viewport)!;
      final shot = engine.shootAt(pt, viewport, [target]);
      expect(shot, isNotNull);
    });

    test('стальная мишень падает после первого попадания', () {
      final engine = SimulatorEngine();
      final popper = _target(1, 28, type: StageElementType.popper);
      engine.resetStates([popper]);
      final viewport = const Size(800, 600);
      final pt = engine.project(1, 28, 0.5, viewport)!;
      final shot = engine.shootAt(pt, viewport, [popper]);
      expect(shot, isNotNull);
      engine.registerHit(shot!);
      expect(engine.isDefeated(popper), isTrue);
      final second = engine.shootAt(pt, viewport, [popper]);
      expect(second, isNull);
    });

    test('не-мишени (барьеры) не поражаются', () {
      final engine = SimulatorEngine();
      final barrier = _target(0, 25, type: StageElementType.vbBarrier1);
      engine.resetStates([barrier]);
      final viewport = const Size(800, 600);
      final pt = engine.project(0, 25, 1.0, viewport)!;
      final shot = engine.shootAt(pt, viewport, [barrier]);
      expect(shot, isNull);
      expect(engine.states.containsKey(barrier.id), isFalse);
    });

    test('ближняя мишень перехватывает луч у дальней', () {
      final engine = SimulatorEngine();
      final far = _target(0, 32);
      final near = _target(0, 42);
      engine.resetStates([far, near]);
      final viewport = const Size(800, 600);
      final pt = engine.project(0, 42, 0.5, viewport)!;
      final shot = engine.shootAt(pt, viewport, [far, near]);
      expect(shot, isNotNull);
      expect(shot!.element.id, near.id);
    });
  });

  group('SimulatorEngine: счёт', () {
    test('defeatedCount и allDefeated', () {
      final engine = SimulatorEngine();
      final a = _target(0, 30);
      final b = _target(2, 30);
      engine.resetStates([a, b]);
      expect(engine.defeatedCount, 0);
      expect(engine.allDefeated(), isFalse);
      engine.states[a.id]!.hits = 1;
      expect(engine.defeatedCount, 1);
      expect(engine.allDefeated(), isFalse);
      engine.states[b.id]!.hits = 2;
      expect(engine.defeatedCount, 2);
      expect(engine.allDefeated(), isTrue);
    });

    test('isShootable только для целевых категорий', () {
      expect(
        SimulatorEngine.isShootable(_target(0, 0)),
        isTrue,
      );
      expect(
        SimulatorEngine.isShootable(
          _target(0, 0, type: StageElementType.vbBarrel),
        ),
        isFalse,
      );
      expect(
        SimulatorEngine.isShootable(
          _target(0, 0, type: StageElementType.faultLine),
        ),
        isFalse,
      );
    });
  });
}
