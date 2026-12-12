import 'package:flutter_test/flutter_test.dart';

import 'package:mobile_ipsc_designer_app/core/models/stage_element.dart';

void main() {
  group('StageElement: габариты типов', () {
    test('типы мишеней имеют положительные габариты', () {
      for (final type in StageElementType.values) {
        expect(type.width, greaterThan(0), reason: type.name);
        expect(type.height, greaterThan(0), reason: type.name);
      }
    });

    test('copyWith сохраняет поля', () {
      final element = StageElement(
        id: 'a',
        type: StageElementType.ipscStandart,
        position: const Offset(1, 2),
        rotation: 30,
        width: 0.45,
        height: 0.8,
      );
      final moved = element.copyWith(position: const Offset(3, 4));
      expect(moved.position, const Offset(3, 4));
      expect(moved.rotation, 30);
      expect(moved.width, 0.45);
      expect(moved.height, 0.8);
    });

    test('bounds считается от центра', () {
      final element = StageElement(
        id: 'b',
        type: StageElementType.ipscStandart,
        position: const Offset(0, 40),
        width: 1,
        height: 2,
      );
      expect(element.bounds.left, -0.5);
      expect(element.bounds.right, 0.5);
      expect(element.bounds.top, 39);
      expect(element.bounds.bottom, 41);
    });
  });
}
