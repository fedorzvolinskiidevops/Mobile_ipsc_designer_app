import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_ipsc_designer_app/core/models/print_camera.dart';
import 'package:mobile_ipsc_designer_app/core/models/prop_catalog.dart';
import 'package:mobile_ipsc_designer_app/core/models/stage_element.dart';

double depthExtentOf(StageElement e) {
  switch (e.type.archetype) {
    case PropArchetype.stageFrame:
    case PropArchetype.floorDisc:
      return e.height / 2;
    case PropArchetype.floorLine:
      return e.width / 2;
    case PropArchetype.billboard:
      return 0.35;
  }
}

void main() {
  test('fitFocus keeps near-edge side element inside frame', () {
    const w = 2000.0;
    const h = 1250.0;
    final elements = <StageElement>[
      StageElement(
        id: 'pad',
        type: StageElementType.activatorPad,
        position: Offset(-5.55, 48.5),
        width: 0.175,
        height: 0.125,
      ),
      StageElement(
        id: 't1',
        type: StageElementType.ipscStandart,
        position: Offset(-4.2, 39.5),
        width: 0.45,
        height: 0.8,
      ),
    ];
    final depth = PrintCamera.fitFocus(
      elements: elements,
      width: w,
      height: h,
    );
    expect(depth, greaterThan(PrintCamera.nearY));

    final horizonY = h * 0.14;
    final kv = (h * 0.96 - horizonY) * 2 / PrintCamera.camHeight;
    for (final e in elements) {
      final halfSpan = e.position.dx.abs() + e.width / 2 + 0.3;
      final yNear = e.position.dy + depthExtentOf(e) + 0.3;
      final d = depth - yNear;
      final halfAtElement = kv * halfSpan / d;
      expect(
        halfAtElement,
        lessThanOrEqualTo(w / 2 - PrintCamera.margin + 0.5),
      );
    }
  });
}
