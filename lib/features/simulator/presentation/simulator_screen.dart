import 'dart:async';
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
  Timer? _moveTimer;
  final Set<String> _keys = <String>{};

  @override
  void initState() {
    super.initState();
    _engine.spawnFor(widget.stage.elements);
  }

  @override
  void dispose() {
    _moveTimer?.cancel();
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

  void _ensureTimer() {
    _moveTimer ??= Timer.periodic(
      const Duration(milliseconds: 33),
      (_) => _applyMovement(0.033),
    );
  }

  void _applyMovement(double dt) {
    var f = 0.0;
    var strafe = 0.0;
    var turn = 0.0;
    if (_keys.contains('w')) f += 1;
    if (_keys.contains('s')) f -= 1;
    if (_keys.contains('a')) strafe -= 1;
    if (_keys.contains('d')) strafe += 1;
    if (_keys.contains('left')) turn -= 1;
    if (_keys.contains('right')) turn += 1;
    if (f == 0 && strafe == 0 && turn == 0) {
      _moveTimer?.cancel();
      _moveTimer = null;
      return;
    }
    if (f != 0 || strafe != 0) {
      _engine.move(f, strafe, dt);
    }
    if (turn != 0) {
      _engine.turn(turn, dt);
    }
    setState(() {});
  }

  void _resetRun() {
    setState(() {
      _engine.spawnFor(widget.stage.elements);
      _hitFlash = null;
      _keys.clear();
    });
  }

  static final Map<PhysicalKeyboardKey, String> _moveKeys =
      <PhysicalKeyboardKey, String>{
    PhysicalKeyboardKey.keyW: 'w',
    PhysicalKeyboardKey.keyS: 's',
    PhysicalKeyboardKey.keyA: 'a',
    PhysicalKeyboardKey.keyD: 'd',
    PhysicalKeyboardKey.arrowUp: 'w',
    PhysicalKeyboardKey.arrowDown: 's',
    PhysicalKeyboardKey.arrowLeft: 'left',
    PhysicalKeyboardKey.arrowRight: 'right',
  };

  bool _handleKey(KeyEvent event) {
    final code = _moveKeys[event.physicalKey];
    if (code == null) {
      return false;
    }
    if (event is KeyDownEvent) {
      _keys.add(code);
      _ensureTimer();
    } else if (event is KeyUpEvent) {
      _keys.remove(code);
    } else {
      return true;
    }
    _applyMovement(event is KeyDownEvent ? 0.016 : 0);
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
