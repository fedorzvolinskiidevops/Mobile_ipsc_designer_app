import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_ipsc_designer_app/core/models/stage_element.dart';
import 'package:mobile_ipsc_designer_app/features/editor/presentation/prop_preview.dart';

void main() {
  testWidgets('PropPreview создаёт CustomPaint для каждого из 36 типов',
      (WidgetTester tester) async {
    for (final type in StageElementType.values) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: PropPreview(type: type)),
        ),
      );
      final customPaint = tester.widget<CustomPaint>(
        find.descendant(
          of: find.byType(PropPreview),
          matching: find.byType(CustomPaint),
        ),
      );
      expect(customPaint.painter, isNotNull, reason: 'type ${type.name}');
      expect(customPaint.size, isNotNull);
    }
  });

  testWidgets('Пропорции превью следуют width:height типа',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PropPreview(type: StageElementType.vbBarrier3),
        ),
      ),
    );
    final customPaint = tester.widget<CustomPaint>(
      find.descendant(
        of: find.byType(PropPreview),
        matching: find.byType(CustomPaint),
      ),
    );
    expect(customPaint.size.width, closeTo(40, 0.01));
    expect(customPaint.size.height, closeTo(40 / 1.5, 0.5));
  });
}
