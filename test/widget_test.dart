import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:mobile_ipsc_designer_app/core/models/stage_element.dart';
import 'package:mobile_ipsc_designer_app/features/stage_library/data/stages_repository.dart';
import 'package:mobile_ipsc_designer_app/features/stage_library/providers/stages_provider.dart';
import 'package:mobile_ipsc_designer_app/main.dart';

const ValueKey<String> _canvasKey = ValueKey('galleryCanvas');

ProviderScope _app() => ProviderScope(
      overrides: [
        stagesRepositoryProvider.overrideWith(
          (ref) async => InMemoryStagesRepository(),
        ),
      ],
      child: const IpscDesignerApp(),
    );

RenderCustomPaint _canvasRender(WidgetTester tester) =>
    tester.renderObject<RenderCustomPaint>(find.byKey(_canvasKey));

List<StageElement> _canvasElements(WidgetTester tester) =>
    (_canvasRender(tester).painter as dynamic).elements as List<StageElement>;


Future<void> _placeStandart(WidgetTester tester) async {
  await tester.tap(find.text('Создать'));
  await tester.pumpAndSettle();
  await tester.tap(find.byIcon(Icons.construction));
  await tester.pumpAndSettle();
  await tester.scrollUntilVisible(
    find.text('IPSC Standart'),
    64,
    scrollable: find.descendant(
      of: find.byKey(const ValueKey('paletteList')),
      matching: find.byType(Scrollable),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('IPSC Standart'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Поставить'));
  await tester.pumpAndSettle();
}

Offset _canvasOrigin(WidgetTester tester) =>
    tester.getTopLeft(find.byKey(_canvasKey));

Offset _floorPointToCanvas(WidgetTester tester, double x, double y) {
  final render = _canvasRender(tester);
  final painter = render.painter as dynamic;
  return painter.floorToScreen(x, y, render.size) as Offset;
}

Offset _elementBase(WidgetTester tester, StageElement element) =>
    _floorPointToCanvas(tester, element.position.dx, element.position.dy);

Offset _canvasTapPoint(WidgetTester tester, double x, double y) =>
    _canvasOrigin(tester) + _floorPointToCanvas(tester, x, y);

Offset _canvasBasePoint(WidgetTester tester, StageElement element) =>
    _canvasOrigin(tester) + _elementBase(tester, element);

void main() {
  testWidgets('Библиотека стейджей открывается', (WidgetTester tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    expect(find.text('Библиотека стейджей'), findsOneWidget);
    expect(
      find.text('Стейджей пока нет. Нажмите «Создать».'),
      findsOneWidget,
    );
  });

  testWidgets('Редактор: меню инструментов, подтверждение и установка',
      (WidgetTester tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Создать'));
    await tester.pumpAndSettle();

    expect(find.text('Новый стейдж'), findsOneWidget);
    expect(find.text('Поппер'), findsNothing);

    await tester.tap(find.byIcon(Icons.construction));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Поппер'),
      64,
    scrollable: find.descendant(
      of: find.byKey(const ValueKey('paletteList')),
      matching: find.byType(Scrollable),
    ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Поппер'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Поставить'));
    await tester.pumpAndSettle();

    expect(find.text('Поппер'), findsNothing);
    expect(find.byIcon(Icons.close), findsOneWidget);

    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.close), findsNothing);
  });

  testWidgets('Панель выделения: поворот и изменение размеров',
      (WidgetTester tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    await _placeStandart(tester);
    final origin = _canvasOrigin(tester);
    await tester.tapAt(origin + _floorPointToCanvas(tester, 0, 45));
    await tester.pumpAndSettle();

    final toolbar = find.byKey(const ValueKey('selectionToolbar'));
    final addIcons = find.descendant(of: toolbar, matching: find.byIcon(Icons.add));
    final removeIcons = find.descendant(of: toolbar, matching: find.byIcon(Icons.remove));

    await tester.tap(find.descendant(of: toolbar, matching: find.byIcon(Icons.keyboard_double_arrow_right)));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: toolbar, matching: find.byIcon(Icons.keyboard_double_arrow_right)));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: toolbar, matching: find.byIcon(Icons.keyboard_double_arrow_right)));
    await tester.pumpAndSettle();
    expect(_canvasElements(tester).single.rotation, 30);

    await tester.tap(find.descendant(of: toolbar, matching: find.byIcon(Icons.keyboard_double_arrow_left)));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: toolbar, matching: find.byIcon(Icons.keyboard_double_arrow_left)));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: toolbar, matching: find.byIcon(Icons.keyboard_double_arrow_left)));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: toolbar, matching: find.byIcon(Icons.keyboard_double_arrow_left)));
    await tester.pumpAndSettle();
    expect(_canvasElements(tester).single.rotation, 350);

    await tester.tap(find.descendant(of: toolbar, matching: find.byIcon(Icons.restart_alt)));
    await tester.pumpAndSettle();
    expect(_canvasElements(tester).single.rotation, 0);

    await tester.tap(addIcons.first);
    await tester.pumpAndSettle();
    expect(_canvasElements(tester).single.width, moreOrLessEquals(0.50, epsilon: 0.0001));

    await tester.tap(removeIcons.first);
    await tester.pumpAndSettle();
    expect(_canvasElements(tester).single.width, moreOrLessEquals(0.45, epsilon: 0.0001));
    await tester.tap(removeIcons.first);
    await tester.pumpAndSettle();
    expect(_canvasElements(tester).single.width, moreOrLessEquals(0.40, epsilon: 0.0001));
    // Ракурс-«дрон» не сбрасывается при действиях панели выделения.
    final tiltNow = (_canvasRender(tester).painter as dynamic).cameraTilt as double;
    expect(tiltNow, greaterThan(0.0));

    await tester.tap(addIcons.last);
    await tester.pumpAndSettle();
    expect(_canvasElements(tester).single.height, moreOrLessEquals(0.85, epsilon: 0.0001));

    await tester.tap(removeIcons.last);
    await tester.pumpAndSettle();
    expect(_canvasElements(tester).single.height, moreOrLessEquals(0.80, epsilon: 0.0001));
  });

  testWidgets('Стартовая камера вписывает галерею в канвас',
      (WidgetTester tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Создать'));
    await tester.pumpAndSettle();
    await tester.pumpAndSettle();

    final painter = _canvasRender(tester).painter as dynamic;
    final size = _canvasRender(tester).size;

    // Стартовый ракурс-«дрон»: ось пола (середина дальней кромки и
    // линия огня) внутри кадра. Края пола могут обрезаться кадром —
    // сознательное кадрирование крупнее, как в брифингах.
    expect(painter.cameraTilt, greaterThan(0.0));
    for (final (x, y) in <(double, double)>[
      (0.0, 38.75),
      (0.0, 50.0),
    ]) {
      final pt = painter.floorToScreen(x, y, size) as Offset;
      expect(pt.dy, greaterThanOrEqualTo(0.0), reason: 'x=$x y=$y');
      expect(pt.dy, lessThanOrEqualTo(size.height), reason: 'x=$x y=$y');
      expect(pt.dx, greaterThanOrEqualTo(0.0), reason: 'x=$x y=$y');
      expect(pt.dx, lessThanOrEqualTo(size.width), reason: 'x=$x y=$y');
    }
  });

  testWidgets('Стрелки клавиатуры двигают выделенную мишень',
      (WidgetTester tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    await _placeStandart(tester);
    final origin = _canvasOrigin(tester);
    final tapPt = origin + _floorPointToCanvas(tester, 0, 45);
    await tester.tapAt(tapPt);
    await tester.pumpAndSettle();
    expect(_canvasElements(tester), hasLength(1));

    final before = _canvasElements(tester).single.position;
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(
      _canvasElements(tester).single.position.dy,
      lessThan(before.dy),
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      _canvasElements(tester).single.position.dy,
      moreOrLessEquals(before.dy, epsilon: 0.0001),
    );
  });

  testWidgets('Тап по существующей мишени не создаёт дубликат, старые двигаются',
      (WidgetTester tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    await _placeStandart(tester);
    final origin = _canvasOrigin(tester);
    await tester.tapAt(origin + _floorPointToCanvas(tester, 0, 41));
    await tester.pumpAndSettle();
    expect(_canvasElements(tester), hasLength(1));

    await tester.tapAt(_canvasTapPoint(tester, 1.0, 41));
    await tester.pumpAndSettle();
    expect(_canvasElements(tester), hasLength(2));
    final second = _canvasElements(tester).last;

    // Второй тап — по центру карточки второй мишени (не по полу), чтобы
    // проверить, что тап по существующей мишени не создаёт дубликат.
    final secondCard = _floorPointToCanvas(
      tester,
      second.position.dx,
      second.position.dy,
    );
    final hitPoint = _canvasOrigin(tester) + secondCard - const Offset(0, 10);
    await tester.tapAt(hitPoint);
    await tester.pumpAndSettle();
    expect(_canvasElements(tester), hasLength(2));

    final before = _canvasElements(tester).first.position;
    final dragGesture = await tester.startGesture(
      _canvasBasePoint(tester, _canvasElements(tester).first) - const Offset(0, 10),
    );
    for (var i = 0; i < 15; i++) {
      await dragGesture.moveBy(const Offset(0, -10));
      await tester.pump();
    }
    await dragGesture.up();
    await tester.pumpAndSettle();
    expect(_canvasElements(tester), hasLength(2));
    expect(
      _canvasElements(tester).first.position.dy,
      lessThan(before.dy),
    );
  });

  testWidgets('Мишень прилипает к соседней и отлипает при оттягивании',
      (WidgetTester tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    await _placeStandart(tester);
    final origin = _canvasOrigin(tester);
    await tester.tapAt(origin + _floorPointToCanvas(tester, 0, 41));
    await tester.pumpAndSettle();
    final first = _canvasElements(tester).first;

    await tester.tapAt(_canvasTapPoint(tester, 0.42, first.position.dy));
    await tester.pumpAndSettle();
    expect(_canvasElements(tester), hasLength(2));

    final dragStart = _canvasBasePoint(tester, _canvasElements(tester).last) - const Offset(0, 5);
    final gesture = await tester.startGesture(dragStart);
    for (var i = 0; i < 7; i++) {
      await gesture.moveBy(const Offset(4, 0));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    await gesture.up();
    await tester.pumpAndSettle();
    final secondElement = _canvasElements(tester).last;
    final second = secondElement.position;
    expect(
      second.dx,
      moreOrLessEquals(first.position.dx + first.width / 2 + secondElement.width / 2, epsilon: 0.0001),
    );
    expect(second.dy, moreOrLessEquals(first.position.dy, epsilon: 0.0001));

    final dragStart2 = _canvasBasePoint(tester, _canvasElements(tester).last) - const Offset(0, 5);
    final releaseGesture = await tester.startGesture(dragStart2);
    for (var i = 0; i < 15; i++) {
      await releaseGesture.moveBy(const Offset(0, -10));
      await tester.pump();
    }
    await releaseGesture.up();
    await tester.pumpAndSettle();
    final released = _canvasElements(tester).last.position;
    expect(
      (released - second).distance,
      greaterThan(1.0),
    );
  });

  testWidgets('Диалог брифинга: поля, MAS-блок, матч сохраняются',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Создать'));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.description_outlined));
    await tester.pumpAndSettle();

    expect(find.text('Брифинг упражнения'), findsOneWidget);
    expect(find.text('Код упражнения (например, C4)'), findsOneWidget);
    expect(find.text('1. Вид упражнения'), findsOneWidget);
    expect(find.text('2. Минимум выстрелов'), findsOneWidget);
    expect(find.text('3. Максимум очков'), findsOneWidget);
    expect(find.text('4. Зачетных попаданий'), findsOneWidget);
    expect(find.text('5. Мишени'), findsOneWidget);

    final dialogList = find
        .descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        )
        .first;

    await tester.scrollUntilVisible(
      find.text('10. Угол безопасности'),
      120,
      scrollable: dialogList,
    );
    await tester.pumpAndSettle();

    expect(find.text('6. Положение оружия'), findsOneWidget);
    expect(find.text('7. Стартовое положение'), findsOneWidget);
    expect(find.text('8. Процедура выполнения'), findsOneWidget);
    expect(find.text('9. Старт по'), findsOneWidget);
    expect(find.text('10. Угол безопасности'), findsOneWidget);
    expect(find.text('Для карабина с ручным перезаряжением'), findsOneWidget);
    expect(
      find.text('Применяется ускоренный подсчет очков'),
      findsOneWidget,
    );
    expect(find.text('Матч (колонтитул PDF)'), findsOneWidget);

    Future<void> scrollTo(Finder target) async {
      await tester.scrollUntilVisible(target, 120, scrollable: dialogList);
      await tester.pumpAndSettle();
    }

    await scrollTo(find.text('9. Старт по'));
    await tester.enterText(
      find.widgetWithText(TextField, '9. Старт по'),
      'По звуку',
    );
    await tester.pump();

    await scrollTo(find.text('10. Угол безопасности'));
    await tester.enterText(
      find.widgetWithText(TextField, '10. Угол безопасности'),
      '180',
    );
    await tester.pump();

    await scrollTo(find.text('Название матча'));
    await tester.enterText(
      find.widgetWithText(TextField, 'Название матча'),
      'Финал Кубка России',
    );
    await tester.pump();
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();

    await scrollTo(find.text('Отмена'));
    await tester.tap(find.text('Применить'));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.description_outlined));
    await tester.pumpAndSettle();

    await scrollTo(find.text('9. Старт по'));
    expect(
      find.widgetWithText(TextField, 'По звуку'),
      findsOneWidget,
    );

    await scrollTo(find.text('Название матча'));
    expect(
      find.widgetWithText(TextField, 'Финал Кубка России'),
      findsOneWidget,
    );
  });
}
