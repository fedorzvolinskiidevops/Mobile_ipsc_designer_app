import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../../core/models/stage.dart';
import '../../../core/models/stage_element.dart';
import 'simulator_painter.dart';
import '../logic/simulator_engine.dart';

/// Экран-симулятор от 1-го лица: пройти упражнение и проверить мишени.
/// Управление:
///  - тап — выстрел (в центре или в точку тапа);
///  - драг по канвасу — поворот камеры;
///  - WASD / стрелки — движение (десктоп);
///  - кнопки внизу — вперёд/назад/влево/вправо и повороты (мобилка).
class SimulatorScreen extends StatefulWidget {
  const SimulatorScreen({super.key, required this.stage});

  final Stage stage;

  static Route<void> route(Stage stage) {
    return MaterialPageRoute<void>(
      builder: (_) => SimulatorScreen(stage: stage),
    );
  }

  @override
  State<SimulatorScreen> createState() => _SimulatorScreenState();
}

class _SimulatorScreenState extends State<SimulatorScreen> {
  final SimulatorEngine _engine = SimulatorEngine();
  final FocusNode _focusNode = FocusNode();
  Offset? _hitFlash;

  @override
  void initState() {
    super.initState();
    _engine.resetStates(widget.stage.elements);
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  List<StageElement> get _elements => widget.stage.elements;

  void _shootAt(Offset point, Size viewport) {
    final shot = _engine.shootAt(point, viewport, _elements);
    if (shot == null) {
      setState(() => _hitFlash = null);
      return;
    }
    _engine.registerHit(shot);
    setState(() => _hitFlash = point);
  }

  void _resetRun() {
    setState(() {
      _engine.camera.reset();
      _engine.resetStates(widget.stage.elements);
      _hitFlash = null;
    });
  }

  bool _handleKey(KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return false;
    }
    const dt = 0.16;
    switch (event.logicalKey) {
      case LogicalKeyboardKey.keyW:
      case LogicalKeyboardKey.arrowUp:
        _engine.move(1, 0, dt);
      case LogicalKeyboardKey.keyS:
      case LogicalKeyboardKey.arrowDown:
        _engine.move(-1, 0, dt);
      case LogicalKeyboardKey.keyA:
        _engine.move(0, -1, dt);
      case LogicalKeyboardKey.keyD:
        _engine.move(0, 1, dt);
      case LogicalKeyboardKey.arrowLeft:
        _engine.turn(-1, dt);
      case LogicalKeyboardKey.arrowRight:
        _engine.turn(1, dt);
      case LogicalKeyboardKey.space:
      case LogicalKeyboardKey.enter:
        return false;
      default:
        return false;
    }
    setState(() {});
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final targetsTotal = _engine.states.length;
    final targetsHit = _engine.defeatedCount;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: Text('Симулятор — ${widget.stage.title}'),
        actions: <Widget>[
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Сбросить попытку',
            onPressed: _resetRun,
          ),
        ],
      ),
      body: Focus(
        focusNode: _focusNode,
        autofocus: true,
        onKeyEvent: (node, event) =>
            _handleKey(event) ? KeyEventResult.handled : KeyEventResult.ignored,
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(
                children: <Widget>[
                  const Icon(Icons.adjust, size: 16),
                  const SizedBox(width: 6),
                  Text('Поражено: $targetsHit из $targetsTotal'),
                  const Spacer(),
                  if (_engine.allDefeated() && targetsTotal > 0)
                    Text(
                      'Упражнение пройдено!',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.primary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (BuildContext context, BoxConstraints constraints) {
                  final size = constraints.biggest;
                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapUp: (TapUpDetails details) =>
                        _shootAt(details.localPosition, size),
                    onPanUpdate: (DragUpdateDetails details) {
                      _engine.turn(
                        details.delta.dx / math.max(size.width, 1) * 260,
                        1,
                      );
                      setState(() {});
                    },
                    child: CustomPaint(
                      size: size,
                      painter: SimulatorPainter(
                        engine: _engine,
                        elements: _elements,
                        crosshair: true,
                        hitFlash: _hitFlash,
                      ),
                    ),
                  );
                },
              ),
            ),
            SafeArea(
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: <Widget>[
                    _moveButton(Icons.rotate_left, 'Поворот влево',
                        () => _engine.turn(-1, 0.25)),
                    _moveButton(Icons.arrow_upward, 'Вперёд',
                        () => _engine.move(1, 0, 0.25)),
                    _moveButton(Icons.rotate_right, 'Поворот вправо',
                        () => _engine.turn(1, 0.25)),
                    _moveButton(Icons.arrow_back, 'Назад',
                        () => _engine.move(-1, 0, 0.25)),
                    _moveButton(Icons.arrow_back_ios_new, 'Шаг влево',
                        () => _engine.move(0, -1, 0.25)),
                    _moveButton(Icons.arrow_forward_ios, 'Шаг вправо',
                        () => _engine.move(0, 1, 0.25)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _moveButton(IconData icon, String tooltip, VoidCallback onPressed) {
    return IconButton(
      icon: Icon(icon),
      tooltip: tooltip,
      onPressed: () {
        onPressed();
        setState(() {});
      },
    );
  }
}
