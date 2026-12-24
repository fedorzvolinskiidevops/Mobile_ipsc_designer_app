import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../core/models/prop_catalog.dart';
import '../../../core/models/stage.dart';
import '../../../core/models/stage_element.dart';
import '../../../core/services/stage_pdf_exporter.dart';
import '../../../core/models/print_camera.dart';
import '../../stage_library/providers/stages_provider.dart';

class EditorScreen extends ConsumerStatefulWidget {
  const EditorScreen({super.key});

  @override
  ConsumerState<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends ConsumerState<EditorScreen> {
  static const _uuid = Uuid();

  late Stage _stage;
  bool _stageInitialized = false;
  String? _selectedElementId;
  bool _saving = false;
  bool _saved = false;
  bool _exporting = false;
  final GlobalKey _canvasKey = GlobalKey();
  StageElementType? _armedTool;
  bool _eraserMode = false;
  bool _draggingElement = false;
  (double, double)? _drawStart;
  (double, double)? _drawCurrent;
  Offset _lastDelta = Offset.zero;
  String? _pointerDownHit;
  Offset _dragRawPos = Offset.zero;
  final FocusNode _canvasFocus = FocusNode();
  double _cameraScale = 1.0;
  Offset _cameraOffset = Offset.zero;
  bool _cameraGesture = false;
  double _cameraStartScale = 1.0;
  Offset _cameraStartFocal = Offset.zero;
  Offset _cameraStartOffset = Offset.zero;
  bool _cameraFitPending = true;
  double _poseTiltDeg = 0;
  double _poseCamHeight = _Perspective.referenceCamHeight;
  double? _poseCamY;
  double _poseCamX = 0;
  double _poseYawDeg = 0;
  double? _poseFocal;
  double? _posePrincipal;
  GalleryBounds? _poseBounds;
  Size? _poseSize;

  _Perspective _perspectiveFor(Size size) => _Perspective(
        size,
        scale: _cameraScale,
        offset: _cameraOffset,
        camHeight: _poseCamHeight,
        tiltDeg: _poseTiltDeg,
        cameraY: _poseCamY,
        camX: _poseCamX,
        yawDeg: _poseYawDeg,
        focal: _poseFocal,
        principalY: _posePrincipal,
      );

  /// Ракурс по умолчанию — тот же, что в PDF: дрон по центру передней
  /// кромки галереи, наклон ~32° вниз. Мишени расставляются прямо в
  /// этом виде.
  void _fitCameraToGallery(Size size) {
    final bounds = GalleryBounds.of(_stage.elements);
    final pose = PrintCamera.printTilt(
      elements: _stage.elements,
      bounds: bounds,
    );
    final camHeight = PrintCamera.camHeight * PrintCamera.lift;
    final frame = PrintCamera.frame(
      bounds: bounds,
      standoff: pose.standoff,
      camHeight: camHeight,
      tiltDeg: pose.tiltDeg,
      elements: _stage.elements,
      camX: pose.camX,
      yawDeg: pose.yawDeg,
      width: size.width,
      height: size.height,
      keepFireLine: true,
    );
    _poseTiltDeg = pose.tiltDeg;
    _poseCamHeight = camHeight;
    _poseCamY = bounds.nearEdge + pose.standoff;
    _poseCamX = pose.camX;
    _poseYawDeg = pose.yawDeg;
    _poseFocal = frame.focal;
    _posePrincipal = frame.principal;
    _poseBounds = bounds;
    _poseSize = size;
    _cameraScale = 1.0;
    _cameraOffset = Offset.zero;
    _cameraFitPending = false;
  }

  /// Пересчёт оптики под новый размер канваса: поза камеры сохраняется,
  /// кадр пересчитывается по зафиксированным границам фита (не по
  /// текущему стейджу), точка пола в центре кадра остаётся на месте.
  void _updatePoseOptics(Size size) {
    final oldFocal = _poseFocal;
    final oldPrincipal = _posePrincipal;
    final p = _perspectiveFor(size);
    final anchor = p.floorFromScreen(
      Offset(size.width / 2, size.height / 2),
    );
    final bounds = _poseBounds ?? GalleryBounds.of(_stage.elements);
    final frame = PrintCamera.frame(
      bounds: bounds,
      standoff: _poseCamY! - bounds.nearEdge,
      camHeight: _poseCamHeight,
      tiltDeg: _poseTiltDeg,
      elements: const [],
      camX: _poseCamX,
      yawDeg: _poseYawDeg,
      width: size.width,
      height: size.height,
      keepFireLine: true,
    );
    _poseFocal = frame.focal;
    _posePrincipal = frame.principal;
    _poseSize = size;
    if (anchor != null) {
      final base = _Perspective(
        size,
        camHeight: _poseCamHeight,
        tiltDeg: _poseTiltDeg,
        cameraY: _poseCamY,
        camX: _poseCamX,
        yawDeg: _poseYawDeg,
        focal: _poseFocal,
        principalY: _posePrincipal,
      ).floorPoint(anchor.$1, anchor.$2);
      _cameraOffset += Offset(
        size.width / 2 - (base.dx * _cameraScale + _cameraOffset.dx),
        size.height / 2 - (base.dy * _cameraScale + _cameraOffset.dy),
      );
    } else if (oldFocal != null && oldPrincipal != null) {
      // Якорь вне пола (смотрим в небо): сохраняем масштаб по высоте.
      final k = _poseFocal! / oldFocal;
      _cameraScale *= k;
      _cameraOffset = Offset(
        size.width / 2 * (1 - k) + _cameraOffset.dx * k,
        size.height / 2 * (1 - k) + _cameraOffset.dy * k,
      );
    } else {
      _cameraScale = 1.0;
      _cameraOffset = Offset.zero;
    }
  }

  @override
  void dispose() {
    _canvasFocus.dispose();
    super.dispose();
  }

  void _ensureStage(BuildContext context) {
    if (_stageInitialized) {
      return;
    }
    final args = ModalRoute.of(context)!.settings.arguments;
    if (args is Stage) {
      _stage = args;
    } else {
      _stage = Stage(id: _uuid.v4(), title: 'Новый стейдж');
    }
    _stageInitialized = true;
  }

  StageElement? get _selectedElement {
    for (final element in _stage.elements) {
      if (element.id == _selectedElementId) {
        return element;
      }
    }
    return null;
  }

  int get _targetCount => _stage.elements
      .where((element) =>
          targetPropCategories.contains(element.type.category))
      .length;

  void _updateStage(Stage stage) {
    setState(() {
      _stage = stage;
      _saved = false;
    });
  }

  void _updateElement(StageElement element) {
    _updateStage(_stage.copyWith(elements: <StageElement>[
      for (final existing in _stage.elements)
        if (existing.id == element.id) element else existing,
    ]));
  }

  void _placeElement(StageElementType type, double x, double y) {
    final size = type.defaultSize;
    var element = StageElement(
      id: _uuid.v4(),
      type: type,
      position: Offset(x, y),
      width: size.width,
      height: size.height,
    );
    element = element.copyWith(
      position: _clampToGallery(element, element.position),
    );
    _updateStage(_stage.copyWith(
      elements: <StageElement>[..._stage.elements, element],
    ));
    setState(() => _selectedElementId = element.id);
  }

  Offset _clampToGallery(StageElement element, Offset position) {
    final rot = element.rotation * math.pi / 180;
    final cosR = math.cos(rot).abs();
    final sinR = math.sin(rot).abs();
    final halfX = (cosR * element.width + sinR * element.height) / 2;
    final halfY = (sinR * element.width + cosR * element.height) / 2;
    final loX = -_Perspective.stageHalfWidth + halfX;
    final hiX = _Perspective.stageHalfWidth - halfX;
    final x = loX <= hiX ? position.dx.clamp(loX, hiX) : (loX + hiX) / 2;
    final loY = _Perspective.farY + halfY;
    final hiY = _Perspective.nearY - halfY;
    final y = loY <= hiY ? position.dy.clamp(loY, hiY) : (loY + hiY) / 2;
    return Offset(x, y);
  }

  void _deleteSelected() {
    final selected = _selectedElementId;
    if (selected == null) {
      return;
    }
    _updateStage(_stage.copyWith(
      elements: <StageElement>[
        for (final element in _stage.elements)
          if (element.id != selected) element,
      ],
    ));
    setState(() => _selectedElementId = null);
  }

  Future<void> _renameStage() async {
    final controller = TextEditingController(text: _stage.title);
    final newTitle = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('Переименовать стейдж'),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Название'),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.of(dialogContext).pop(controller.text.trim()),
              child: const Text('Переименовать'),
            ),
          ],
        );
      },
    );
    controller.dispose();
    if (newTitle == null || newTitle.isEmpty) {
      return;
    }
    _updateStage(_stage.copyWith(title: newTitle));
  }

  Future<void> _editBriefing() async {
    final b = _stage.briefing;
    final autoTargets = stageTargetsSummary(_stage.elements);
    final controllers = <String, TextEditingController>{
      'exerciseCode': TextEditingController(text: b.exerciseCode),
      'exerciseKind': TextEditingController(text: b.exerciseKind),
      'minShots': TextEditingController(text: b.minShots),
      'maxPoints': TextEditingController(text: b.maxPoints),
      'scoringHits': TextEditingController(
        text: b.scoringHits.isNotEmpty
            ? b.scoringHits
            : () {
                final count = scoringHitsCount(_stage.elements);
                return count > 0 ? '$count' : '';
              }(),
      ),
      'targets': TextEditingController(
        text: b.targets.isEmpty ? autoTargets : b.targets,
      ),
      'weaponPosition': TextEditingController(text: b.weaponPosition),
      'startPosition': TextEditingController(text: b.startPosition),
      'procedure': TextEditingController(text: b.procedure),
      'startSignal': TextEditingController(text: b.startSignal),
      'safetyAngle': TextEditingController(text: b.safetyAngle),
      'masMinShots': TextEditingController(text: b.masMinShots),
      'masMaxPoints': TextEditingController(text: b.masMaxPoints),
      'masScoringHits': TextEditingController(text: b.masScoringHits),
      'masMaxPointsMas': TextEditingController(text: b.masMaxPointsMas),
      'rapidScoring': TextEditingController(
        text: b.rapidScoring ? '1' : '',
      ),
      'matchTitle': TextEditingController(text: _stage.matchInfo.title),
      'matchDates': TextEditingController(text: _stage.matchInfo.dates),
      'matchCity': TextEditingController(text: _stage.matchInfo.city),
    };
    var rapidScoring = b.rapidScoring;
    final result = await showDialog<StageBriefing>(
      context: context,
      builder: (BuildContext dialogContext) {
        return StatefulBuilder(
          builder: (BuildContext context, void Function(void Function()) setState) {
            return AlertDialog(
              title: const Text('Брифинг упражнения'),
              content: SizedBox(
                width: 420,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.heightOf(context) * 0.6,
                    maxWidth: 420,
                  ),
                  child: ListView(
                    shrinkWrap: true,
                    children: <Widget>[
                      _briefingField(
                        controllers,
                        'Код упражнения (например, C4)',
                        'exerciseCode',
                      ),
                      _briefingField(
                        controllers,
                        '1. Вид упражнения',
                        'exerciseKind',
                      ),
                      _briefingField(
                        controllers,
                        '2. Минимум выстрелов',
                        'minShots',
                      ),
                      _briefingField(
                        controllers,
                        '3. Максимум очков',
                        'maxPoints',
                      ),
                      _briefingField(
                        controllers,
                        '4. Зачетных попаданий',
                        'scoringHits',
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: () => setState(() {
                              controllers['targets']!.text =
                                  stageTargetsSummary(_stage.elements);
                              final count =
                                  scoringHitsCount(_stage.elements);
                              controllers['scoringHits']!.text =
                                  count > 0 ? '$count' : '';
                            }),
                            icon: const Icon(Icons.auto_fix_high, size: 18),
                            label: const Text('Заполнить по галерее'),
                          ),
                        ),
                      ),
                      _briefingField(
                        controllers,
                        '5. Мишени',
                        'targets',
                      ),
                      _briefingField(
                        controllers,
                        '6. Положение оружия',
                        'weaponPosition',
                      ),
                      _briefingField(
                        controllers,
                        '7. Стартовое положение',
                        'startPosition',
                      ),
                      _briefingField(
                        controllers,
                        '8. Процедура выполнения',
                        'procedure',
                        maxLines: 3,
                      ),
                      _briefingField(controllers, '9. Старт по', 'startSignal'),
                      _briefingField(
                        controllers,
                        '10. Угол безопасности',
                        'safetyAngle',
                      ),
                      const Divider(height: 24),
                      const Text('Для карабина с ручным перезаряжением'),
                      _briefingField(
                        controllers,
                        'Минимум выстрелов',
                        'masMinShots',
                      ),
                      _briefingField(
                        controllers,
                        'Максимум очков',
                        'masMaxPoints',
                      ),
                      _briefingField(
                        controllers,
                        'Зачетных попаданий',
                        'masScoringHits',
                      ),
                      _briefingField(
                        controllers,
                        'Максимум очков (MAS)',
                        'masMaxPointsMas',
                      ),
                      const Divider(height: 24),
                      SwitchListTile(
                        title: const Text('Применяется ускоренный подсчет очков'),
                        value: rapidScoring,
                        onChanged: (value) => setState(() {
                          rapidScoring = value;
                        }),
                      ),
                      const Divider(height: 24),
                      const Text('Матч (колонтитул PDF)'),
                      _briefingField(
                        controllers,
                        'Название матча',
                        'matchTitle',
                      ),
                      _briefingField(
                        controllers,
                        'Даты (например, 11 — 16 Ноября 2026)',
                        'matchDates',
                      ),
                      _briefingField(
                        controllers,
                        'Город (например, г. Санкт-Петербург)',
                        'matchCity',
                      ),
                    ],
                  ),
                ),
              ),
              actions: <Widget>[
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('Отмена'),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(dialogContext).pop(
                    StageBriefing(
                      exerciseCode: controllers['exerciseCode']!.text.trim(),
                      exerciseKind: controllers['exerciseKind']!.text.trim(),
                      minShots: controllers['minShots']!.text.trim(),
                      maxPoints: controllers['maxPoints']!.text.trim(),
                      scoringHits: controllers['scoringHits']!.text.trim(),
                      targets: controllers['targets']!.text.trim(),
                      weaponPosition:
                          controllers['weaponPosition']!.text.trim(),
                      startPosition: controllers['startPosition']!.text.trim(),
                      procedure: controllers['procedure']!.text.trim(),
                      startSignal: controllers['startSignal']!.text.trim(),
                      safetyAngle: controllers['safetyAngle']!.text.trim(),
                      masMinShots: controllers['masMinShots']!.text.trim(),
                      masMaxPoints: controllers['masMaxPoints']!.text.trim(),
                      masScoringHits:
                          controllers['masScoringHits']!.text.trim(),
                      masMaxPointsMas:
                          controllers['masMaxPointsMas']!.text.trim(),
                      rapidScoring: rapidScoring,
                    ),
                  ),
                  child: const Text('Применить'),
                ),
              ],
            );
          },
        );
      },
    );
    for (final controller in controllers.values) {
      controller.dispose();
    }
    if (result == null) {
      return;
    }
    _updateStage(
      _stage.copyWith(
        briefing: result,
        matchInfo: MatchInfo(
          title: controllers['matchTitle']!.text.trim(),
          dates: controllers['matchDates']!.text.trim(),
          city: controllers['matchCity']!.text.trim(),
        ),
      ),
    );
  }

  Widget _briefingField(
    Map<String, TextEditingController> controllers,
    String label,
    String key, {
    int maxLines = 1,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: TextField(
        controller: controllers[key],
        maxLines: maxLines,
        decoration: InputDecoration(
          labelText: label,
          isDense: true,
          border: const OutlineInputBorder(),
        ),
      ),
    );
  }

  Future<void> _save() async {
    if (_saving) {
      return;
    }
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(stagesProvider.notifier).save(_stage);
      messenger.showSnackBar(const SnackBar(content: Text('Стейдж сохранён')));
      if (mounted) {
        setState(() {
          _saving = false;
          _saved = true;
        });
      }
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(content: Text('Ошибка сохранения: $error')),
      );
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  Future<void> _exportPdf() async {
    if (_exporting) {
      return;
    }
    setState(() => _exporting = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await WidgetsBinding.instance.endOfFrame;
      final png = await _renderPrintSnapshot();
      final saved = await StagePdfExporter.export(_stage, png);
      if (!saved) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Сохранение отменено')),
        );
      }
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(content: Text('Ошибка экспорта PDF: $error')),
      );
    } finally {
      if (mounted) {
        setState(() => _exporting = false);
      }
    }
  }

  /// Снапшот для PDF: рендер GalleryPainter3D с печатной камерой-«дроном»
  /// (наклон ~30° вниз, песчаный фон без неба), чтобы план читался как
  /// в брифингах Атлима; декорации остаются честным 3D.
  Future<Uint8List> _renderPrintSnapshot() async {
    const width = 2000;
    const height = 1250;
    final bounds = GalleryBounds.of(_stage.elements);
    final tilt = PrintCamera.printTilt(
      elements: _stage.elements,
      bounds: bounds,
    );
    final camHeight = PrintCamera.camHeight * PrintCamera.lift;
    final frame = PrintCamera.frame(
      bounds: bounds,
      standoff: tilt.standoff,
      camHeight: camHeight,
      tiltDeg: tilt.tiltDeg,
      elements: _stage.elements,
      camX: tilt.camX,
      yawDeg: tilt.yawDeg,
    );
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    GalleryPainter3D(
      elements: _stage.elements,
      selectedId: null,
      cameraScale: 1.0,
      cameraOffset: Offset.zero,
      cameraDepth: tilt.standoff,
      cameraHeight: camHeight,
      fitBounds: bounds,
      cameraTilt: tilt.tiltDeg,
      cameraY: bounds.nearEdge + tilt.standoff,
      cameraCamX: tilt.camX,
      cameraYawDeg: tilt.yawDeg,
      cameraFocal: frame.focal,
      cameraPrincipalY: frame.principal,
    ).paint(canvas, Size(width.toDouble(), height.toDouble()));
    final picture = recorder.endRecording();
    final image = await picture.toImage(width, height);
    final byteData =
        await image.toByteData(format: ui.ImageByteFormat.png);
    if (byteData == null) {
      throw Exception('Не удалось получить изображение');
    }
    return byteData.buffer.asUint8List();
  }

  /// Иконка пункта палитры: точная копия рендера пропа на канвасе —
  /// тот же GalleryPainter3D, печатная поза камеры-«дрона» (по центру,
  /// наклон ~32°), проп стоит в центре суб-кадра.
  static (double standoff, double camHeight, double focal, double principal)
      iconCameraPose(StageElementType type) {
    final element = StageElement(
      id: 'icon',
      type: type,
      position: const Offset(0, 45),
      width: type.width,
      height: type.height,
    );
    final bounds = GalleryBounds.of([element]);
    final pose = PrintCamera.printTilt(
      elements: [element],
      bounds: bounds,
    );
    final camHeight = PrintCamera.camHeight * PrintCamera.lift;
    // Кадр считаем под размер иконки (120×56), иначе проп уходит мимо
    // канвы: focal/principal калиброваны под печатный кадр 2000×1250.
    final frame = PrintCamera.frame(
      bounds: bounds,
      standoff: pose.standoff,
      camHeight: camHeight,
      tiltDeg: pose.tiltDeg,
      elements: [element],
      width: 120,
      height: 56,
      margin: 4,
    );
    return (pose.standoff, camHeight, frame.focal, frame.principal);
  }

  /// Библиотека пропов слева, всегда открыта: у каждого пункта — иконка,
  /// повторяющая рендер на канвасе, и подпись.
  Widget _buildPalette() {
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: SafeArea(
        right: false,
        child: SizedBox(
          width: 132,
          child: Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.all(8),
                child: Row(
                  children: <Widget>[
                    const Icon(Icons.construction, size: 18),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Библиотека',
                        style: Theme.of(context).textTheme.titleSmall,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: ListView(
                  key: const ValueKey('paletteList'),
                  padding: const EdgeInsets.only(bottom: 8),
                  children: <Widget>[
                    for (final category in PropCategory.values) ...<Widget>[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(10, 10, 8, 2),
                        child: Text(
                          '${category.label} '
                          '(${StageElementType.values.where((t) => t.category == category).length})',
                          style: Theme.of(context)
                              .textTheme
                              .labelSmall
                              ?.copyWith(
                                color:
                                    Theme.of(context).colorScheme.primary,
                              ),
                        ),
                      ),
                      for (final type in StageElementType.values)
                        if (type.category == category)
                          _paletteItem(type),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _paletteItem(StageElementType type) {
    final selected = _armedTool == type;
    final (standoff, camHeight, focal, principal) = iconCameraPose(type);
    return InkWell(
      key: ValueKey('palette_${type.name}'),
      onTap: () => setState(() {
        _armedTool = selected ? null : type;
        if (!selected) {
          _selectedElementId = null;
          _eraserMode = false;
        }
      }),
      child: Container(
        color: selected
            ? Theme.of(context).colorScheme.primaryContainer
            : null,
        padding: const EdgeInsets.symmetric(vertical: 3, horizontal: 4),
        child: Column(
          children: <Widget>[
            CustomPaint(
              size: const Size(120, 56),
              painter: _PropIconPainter(
                type: type,
                standoff: standoff,
                camHeight: camHeight,
                focal: focal,
                principal: principal,
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Text(
                type.label,
                style: Theme.of(context).textTheme.labelSmall,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String? _hitTestElement(_Perspective p, Offset point) {
    final candidates = <StageElement>[..._stage.elements];
    candidates.sort((a, b) => b.position.dy.compareTo(a.position.dy));
    for (final element in candidates) {
      final spec = element.type;
      final d = p.depthAt(element.position.dx, element.position.dy);
      final base = p.floorPoint(element.position.dx, element.position.dy);
      if (spec.archetype == PropArchetype.floorLine) {
        final rot = element.rotation * math.pi / 180;
        final dx = math.cos(rot) * element.width / 2;
        final dy = math.sin(rot) * element.width / 2;
        final a = p.floorPoint(
          element.position.dx - dx,
          element.position.dy - dy,
        );
        final b = p.floorPoint(
          element.position.dx + dx,
          element.position.dy + dy,
        );
        if (_distanceToSegment(point, a, b) < 10) {
          return element.id;
        }
        continue;
      }
      if (spec.archetype == PropArchetype.floorDisc) {
        final radius = math.max(p.widthPx(element.width / 2, d), 8.0);
        if ((point - base).distance <= radius) {
          return element.id;
        }
        continue;
      }
      if (spec.archetype == PropArchetype.stageFrame) {
        final rot = element.rotation * math.pi / 180;
        final cosR = math.cos(rot);
        final sinR = math.sin(rot);
        final hw = element.width / 2;
        final hh = element.height / 2;
        final corners = <Offset>[
          p.floorPoint(
            element.position.dx + (-hw * cosR - -hh * sinR),
            element.position.dy + (-hw * sinR + -hh * cosR),
          ),
          p.floorPoint(
            element.position.dx + (hw * cosR - -hh * sinR),
            element.position.dy + (hw * sinR + -hh * cosR),
          ),
          p.floorPoint(
            element.position.dx + (hw * cosR - hh * sinR),
            element.position.dy + (hw * sinR + hh * cosR),
          ),
          p.floorPoint(
            element.position.dx + (-hw * cosR - hh * sinR),
            element.position.dy + (-hw * sinR + hh * cosR),
          ),
        ];
        final poly = Path()
          ..moveTo(corners[0].dx, corners[0].dy)
          ..lineTo(corners[1].dx, corners[1].dy)
          ..lineTo(corners[2].dx, corners[2].dy)
          ..lineTo(corners[3].dx, corners[3].dy)
          ..close();
        if (poly.contains(point)) {
          return element.id;
        }
        continue;
      }
      final w = math.max(p.widthPx(element.width, d), 22.0);
      final h = math.max(p.heightPx(element.height, d), 30.0);
      final rect = Rect.fromLTWH(base.dx - w / 2, base.dy - h, w, h);
      var local = point;
      if (element.rotation != 0) {
        final rot = element.rotation * math.pi / 180;
        final rel = point - rect.center;
        local = Offset(
              rel.dx * math.cos(-rot) - rel.dy * math.sin(-rot),
              rel.dx * math.sin(-rot) + rel.dy * math.cos(-rot),
            ) +
            rect.center;
      }
      if (rect.contains(local)) {
        return element.id;
      }
    }
    return null;
  }

  double _distanceToSegment(Offset point, Offset a, Offset b) {
    final ab = b - a;
    final ap = point - a;
    final lengthSquared = ab.distanceSquared;
    if (lengthSquared == 0) {
      return ap.distance;
    }
    final t =
        ((ap.dx * ab.dx + ap.dy * ab.dy) / lengthSquared).clamp(0.0, 1.0);
    return (point - a - ab * t).distance;
  }

  void _onTapUp(Offset local, Size size) {
    _canvasFocus.requestFocus();
    final p = _perspectiveFor(size);
    if (_eraserMode) {
      _eraseAt(p, local);
      return;
    }
    if (_armedTool != null) {
      if (_armedTool!.archetype == PropArchetype.floorLine) {
        return;
      }
      final hit = _hitTestElement(p, local);
      if (hit != null) {
        setState(() => _selectedElementId = hit);
        return;
      }
      final floor = p.floorFromScreen(local);
      if (floor == null) {
        return;
      }
      _placeElement(_armedTool!, floor.$1, floor.$2);
      return;
    }
    setState(() => _selectedElementId = _hitTestElement(p, local));
  }

  /// Ластик: тап/мазок по линии. Линии пола (жёлтая/красная/пунктир) и
  /// стороны стейдж-рамок (квадратный/прямоугольный стейдж) режутся
  /// по частям: удаляется только кусок, попадающий под ластик,
  /// остатки остаются отдельными элементами.
  void _eraseAt(_Perspective p, Offset local) {
    const cutTolerance = 0.35;
    final floor = p.floorFromScreen(local);
    if (floor == null) {
      return;
    }
    final cut = Offset(floor.$1, floor.$2);
    var changed = false;
    final result = <StageElement>[];
    for (final element in _stage.elements) {
      final rot = element.rotation * math.pi / 180;
      final cosR = math.cos(rot);
      final sinR = math.sin(rot);
      if (element.type.archetype == PropArchetype.floorLine) {
        final a = Offset(
          element.position.dx - cosR * element.width / 2,
          element.position.dy - sinR * element.width / 2,
        );
        final b = Offset(
          element.position.dx + cosR * element.width / 2,
          element.position.dy + sinR * element.width / 2,
        );
        final pieces = _cutSegment(a, b, cut, cutTolerance);
        if (pieces == null) {
          changed = true;
          continue;
        }
        if (pieces.length == 1 &&
            (pieces.first.$1 - a).distance < 1e-9 &&
            (pieces.first.$2 - b).distance < 1e-9) {
          result.add(element);
          continue;
        }
        changed = true;
        for (final piece in pieces) {
          final len = (piece.$2 - piece.$1).distance;
          if (len < 0.2) {
            continue;
          }
          result.add(element.copyWith(
            id: _uuid.v4(),
            position: Offset(
              (piece.$1.dx + piece.$2.dx) / 2,
              (piece.$1.dy + piece.$2.dy) / 2,
            ),
            rotation: math.atan2(
                  piece.$2.dy - piece.$1.dy,
                  piece.$2.dx - piece.$1.dx,
                ) *
                180 /
                math.pi,
            width: len,
          ));
        }
        continue;
      }
      if (element.type.archetype == PropArchetype.stageFrame) {
        final hw = element.width / 2;
        final hh = element.height / 2;
        final sides = <(Offset, Offset)>[
          (
            element.position +
                Offset(-hw * cosR - hh * sinR, -hw * sinR + hh * cosR),
            element.position +
                Offset(hw * cosR - hh * sinR, hw * sinR + hh * cosR),
          ),
          (
            element.position +
                Offset(hw * cosR + hh * sinR, hw * sinR - hh * cosR),
            element.position +
                Offset(-hw * cosR + hh * sinR, -hw * sinR - hh * cosR),
          ),
          (
            element.position +
                Offset(hw * cosR + hh * sinR, hw * sinR - hh * cosR),
            element.position +
                Offset(hw * cosR - hh * sinR, hw * sinR + hh * cosR),
          ),
          (
            element.position +
                Offset(-hw * cosR - hh * sinR, -hw * sinR + hh * cosR),
            element.position +
                Offset(-hw * cosR + hh * sinR, -hw * sinR - hh * cosR),
          ),
        ];
        var frameChanged = false;
        final extra = <StageElement>[];
        for (final side in sides) {
          final pieces = _cutSegment(side.$1, side.$2, cut, cutTolerance);
          if (pieces == null) {
            frameChanged = true;
            continue;
          }
          if (pieces.length == 1 &&
              (pieces.first.$1 - side.$1).distance < 1e-9 &&
              (pieces.first.$2 - side.$2).distance < 1e-9) {
            continue;
          }
          frameChanged = true;
          for (final piece in pieces) {
            final len = (piece.$2 - piece.$1).distance;
            if (len < 0.2) {
              continue;
            }
            extra.add(StageElement(
              id: _uuid.v4(),
              type: StageElementType.faultLine,
              position: Offset(
                (piece.$1.dx + piece.$2.dx) / 2,
                (piece.$1.dy + piece.$2.dy) / 2,
              ),
              rotation: math.atan2(
                    piece.$2.dy - piece.$1.dy,
                    piece.$2.dx - piece.$1.dx,
                  ) *
                  180 /
                  math.pi,
              width: len,
              height: element.type.height,
            ));
          }
        }
        if (frameChanged) {
          changed = true;
          result.addAll(extra);
          continue;
        }
        result.add(element);
        continue;
      }
      result.add(element);
    }
    if (!changed) {
      return;
    }
    _updateStage(_stage.copyWith(elements: result));
    setState(() => _selectedElementId = null);
  }

  /// Делит отрезок [a;b] куском ластика с центром cut и радиусом tolerance.
  /// Возвращает список остатков; null — отрезок удалён целиком.
  List<(Offset, Offset)>? _cutSegment(
    Offset a,
    Offset b,
    Offset cut,
    double tolerance,
  ) {
    final ab = b - a;
    final len2 = ab.dx * ab.dx + ab.dy * ab.dy;
    if (len2 == 0) {
      return null;
    }
    final t = ((cut.dx - a.dx) * ab.dx + (cut.dy - a.dy) * ab.dy) / len2;
    final proj = a + ab * t.clamp(0.0, 1.0);
    if ((cut - proj).distance > tolerance) {
      return <(Offset, Offset)>[(a, b)];
    }
    final piece = <(Offset, Offset)>[];
    final unit = ab / math.sqrt(len2);
    if (t - tolerance / math.sqrt(len2) > 0.05) {
      piece.add((a, proj - unit * 0.05));
    }
    if (1 - t - tolerance / math.sqrt(len2) > 0.05) {
      piece.add((proj + unit * 0.05, b));
    }
    if (piece.isEmpty) {
      return null;
    }
    return piece;
  }

  void _onPanStart(Offset local, Size size) {
    if (_eraserMode) {
      final p = _perspectiveFor(size);
      _eraseAt(p, local);
      return;
    }
    if (_armedTool != null &&
        _armedTool!.archetype == PropArchetype.floorLine) {
      final p = _perspectiveFor(size);
      _drawStart = p.floorFromScreen(local);
      _drawCurrent = _drawStart;
      setState(() {});
      return;
    }
    final p = _perspectiveFor(size);
    final hit = _pointerDownHit ?? _hitTestElement(p, local);
    _pointerDownHit = null;
    setState(() {
      _selectedElementId = hit;
      _draggingElement = hit != null;
      if (hit != null) {
        _dragRawPos = _stage
            .elements
            .firstWhere((element) => element.id == hit)
            .position;
      }
    });
  }

  void _onPanUpdate(Offset local, Size size) {
    if (_eraserMode) {
      final p = _perspectiveFor(size);
      _eraseAt(p, local);
      return;
    }
    if (_armedTool != null &&
        _armedTool!.archetype == PropArchetype.floorLine) {
      if (_drawStart == null) {
        return;
      }
      final p = _perspectiveFor(size);
      setState(() => _drawCurrent = p.floorFromScreen(local) ?? _drawCurrent);
      return;
    }
    if (!_draggingElement) {
      // Галерея статична: одиночный палец по пустому месту не двигает
      // камеру, ракурс меняется только наклоном и зумом.
      return;
    }
    final element = _selectedElement;
    if (element == null) {
      return;
    }
    final p = _perspectiveFor(size);
    // Драг: точка пола под пальцем движется вместе с ним, элемент
    // смещается на ту же дельту в метрах (работает при любом ракурсе).
    final grab = p.floorFromScreen(local - _lastDelta);
    final drop = p.floorFromScreen(local);
    Offset next = _dragRawPos;
    if (grab != null && drop != null) {
      next = Offset(
        _dragRawPos.dx + (drop.$1 - grab.$1),
        _dragRawPos.dy + (drop.$2 - grab.$2),
      );
    }
    _dragRawPos = Offset(
      next.dx.clamp(-_Perspective.stageHalfWidth, _Perspective.stageHalfWidth),
      next.dy.clamp(0.0, _Perspective.nearY),
    );
    _updateElement(
      element.copyWith(
        position: _clampToGallery(
          element,
          _snapAttach(element, _dragRawPos),
        ),
      ),
    );
  }

  Offset _snapAttach(StageElement dragged, Offset position) {
    const snapDistance = 0.3;
    Offset? best;
    var bestDist = double.infinity;
    for (final other in _stage.elements) {
      if (other.id == dragged.id ||
          other.type.archetype != PropArchetype.billboard ||
          other.rotation != 0) {
        continue;
      }
      final candidates = <Offset>[
        Offset(
          other.position.dx - other.width / 2 - dragged.width / 2,
          other.position.dy,
        ),
        Offset(
          other.position.dx + other.width / 2 + dragged.width / 2,
          other.position.dy,
        ),
        Offset(
          other.position.dx,
          other.position.dy - other.height / 2 - dragged.height / 2,
        ),
        Offset(
          other.position.dx,
          other.position.dy + other.height / 2 + dragged.height / 2,
        ),
      ];
      for (final candidate in candidates) {
        final dist = (candidate - position).distance;
        if (dist < bestDist) {
          bestDist = dist;
          best = candidate;
        }
      }
    }
    if (best == null || bestDist > snapDistance) {
      return position;
    }
    return Offset(
      best.dx.clamp(-_Perspective.stageHalfWidth, _Perspective.stageHalfWidth),
      best.dy.clamp(_Perspective.farY, _Perspective.nearY),
    );
  }

  void _onPanEnd() {
    if (_armedTool != null &&
        _armedTool!.archetype == PropArchetype.floorLine) {
      final start = _drawStart;
      final current = _drawCurrent;
      if (start != null && current != null) {
        final startPt = Offset(
          start.$1.clamp(-_Perspective.stageHalfWidth, _Perspective.stageHalfWidth),
          start.$2.clamp(_Perspective.farY, _Perspective.nearY),
        );
        final currentPt = Offset(
          current.$1.clamp(-_Perspective.stageHalfWidth, _Perspective.stageHalfWidth),
          current.$2.clamp(_Perspective.farY, _Perspective.nearY),
        );
        final dx = currentPt.dx - startPt.dx;
        final dy = currentPt.dy - startPt.dy;
        final length = math.sqrt(dx * dx + dy * dy);
        if (length >= 0.5) {
          final strokeA = startPt;
          final strokeB = currentPt;
          final erased = <String>{};
          final remaining = <StageElement>[];
          for (final existing in _stage.elements) {
            if (existing.type.archetype != PropArchetype.floorLine) {
              remaining.add(existing);
              continue;
            }
            final lineA = Offset(
              existing.position.dx -
                  math.cos(existing.rotation * math.pi / 180) *
                      existing.width /
                      2,
              existing.position.dy -
                  math.sin(existing.rotation * math.pi / 180) *
                      existing.width /
                      2,
            );
            final lineB = Offset(
              existing.position.dx +
                  math.cos(existing.rotation * math.pi / 180) *
                      existing.width /
                      2,
              existing.position.dy +
                  math.sin(existing.rotation * math.pi / 180) *
                      existing.width /
                      2,
            );
            if (_segmentsOverlap(strokeA, strokeB, lineA, lineB)) {
              erased.add(existing.id);
            } else {
              remaining.add(existing);
            }
          }
          final element = StageElement(
            id: _uuid.v4(),
            type: _armedTool!,
            position: Offset(
              (startPt.dx + currentPt.dx) / 2,
              (startPt.dy + currentPt.dy) / 2,
            ),
            rotation: math.atan2(dy, dx) * 180 / math.pi,
            width: length,
            height: _armedTool!.height,
          );
          _updateStage(_stage.copyWith(
            elements: <StageElement>[...remaining, element],
          ));
          if (erased.isNotEmpty) {
            setState(() {
              _drawStart = null;
              _drawCurrent = null;
            });
            return;
          }
        }
      }
      setState(() {
        _drawStart = null;
        _drawCurrent = null;
      });
      return;
    }
    setState(() => _draggingElement = false);
  }

  /// Новая линия стирает старую, только если она реально проходит НАД ней:
  /// оба конца старой линии лежат близко к новому отрезку (не касание концами).
  bool _segmentsOverlap(Offset p1, Offset p2, Offset p3, Offset p4) {
    const snapTolerance = 0.25;
    double distToSegment(Offset point, Offset a, Offset b) {
      final ab = b - a;
      final t = ((point.dx - a.dx) * ab.dx + (point.dy - a.dy) * ab.dy) /
          (ab.dx * ab.dx + ab.dy * ab.dy);
      final clamped = t.clamp(0.0, 1.0);
      final proj = Offset(a.dx + ab.dx * clamped, a.dy + ab.dy * clamped);
      return (point - proj).distance;
    }

    final d3 = distToSegment(p3, p1, p2);
    final d4 = distToSegment(p4, p1, p2);
    return d3 < snapTolerance && d4 < snapTolerance;
  }

  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    if (_selectedElementId == null ||
        (event is! KeyDownEvent && event is! KeyRepeatEvent)) {
      return KeyEventResult.ignored;
    }
    final step = HardwareKeyboard.instance.isShiftPressed ? 0.5 : 0.1;
    double? dx;
    double? dy;
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowLeft:
        dx = -step;
      case LogicalKeyboardKey.arrowRight:
        dx = step;
      case LogicalKeyboardKey.arrowUp:
        dy = -step;
      case LogicalKeyboardKey.arrowDown:
        dy = step;
      default:
        return KeyEventResult.ignored;
    }
    final element = _selectedElement;
    if (element == null) {
      return KeyEventResult.ignored;
    }
    _updateElement(
      element.copyWith(
        position: _clampToGallery(
          element,
          Offset(
            element.position.dx + (dx ?? 0),
            element.position.dy + (dy ?? 0),
          ),
        ),
      ),
    );
    return KeyEventResult.handled;
  }

  void _zoomAt(Offset anchor, double newScale) {
    final clamped = newScale.clamp(0.3, 4.0);
    setState(() {
      final ratio = clamped / _cameraScale;
      _cameraOffset = anchor - (anchor - _cameraOffset) * ratio;
      _cameraScale = clamped;
    });
  }

  void _rotateSelected(double delta) {
    final element = _selectedElement;
    if (element == null) {
      return;
    }
    final next = ((element.rotation + delta) % 360 + 360) % 360;
    _updateElement(element.copyWith(rotation: next));
  }

  void _pitchSelected(double delta) {
    final element = _selectedElement;
    if (element == null) {
      return;
    }
    var next = (element.pitch + delta) % 360;
    if (next > 180) {
      next -= 360;
    }
    _updateElement(element.copyWith(pitch: next));
  }

  void _turnToWall(int side) {
    final element = _selectedElement;
    if (element == null) {
      return;
    }
    final target = side > 0 ? 90.0 : -90.0;
    final norm = ((element.rotation + 180) % 360 + 360) % 360 - 180;
    if (norm == target) {
      return;
    }
    var next = norm + side * 10.0;
    if ((side > 0 && next > target) || (side < 0 && next < target)) {
      next = target;
    }
    _updateElement(element.copyWith(rotation: (next + 360) % 360));
  }

  void _resizeSelected({double? width, double? height}) {
    final element = _selectedElement;
    if (element == null) {
      return;
    }
    _updateElement(
      element.copyWith(
        width: (width ?? element.width).clamp(0.05, 20.0),
        height: (height ?? element.height).clamp(0.05, 20.0),
      ),
    );
  }

  Widget _zoomButton(IconData icon, String tooltip, VoidCallback onPressed) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Material(
        color: Colors.black38,
        borderRadius: BorderRadius.circular(24),
        child: IconButton(
          icon: Icon(icon, size: 24),
          tooltip: tooltip,
          onPressed: onPressed,
        ),
      ),
    );
  }

  Widget _buildSelectionToolbar(StageElement element) {
    return Container(
      key: const ValueKey('selectionToolbar'),
      width: double.infinity,
      color: Colors.black26,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      child: Wrap(
        children: <Widget>[
            _toolbarButton(
              Icons.rotate_left,
              'Повернуть против часовой на 15°',
              () => _rotateSelected(-15),
            ),
            _toolbarButton(
              Icons.rotate_right,
              'Повернуть по часовой на 15°',
              () => _rotateSelected(15),
            ),
            _toolbarDivider(),
            _toolbarButton(
              Icons.flip_to_back,
              'Наклонить параллельно полу (от себя) на 45°',
              () => _pitchSelected(-45),
            ),
            _toolbarButton(
              Icons.flip_to_front,
              'Вернуть вертикально (к себе) на 45°',
              () => _pitchSelected(45),
            ),
            _toolbarDivider(),
            _toolbarButton(
              Icons.keyboard_double_arrow_left,
              'Развернуть к левой стене на 10°',
              () => _turnToWall(-1),
            ),
            _toolbarButton(
              Icons.keyboard_double_arrow_right,
              'Развернуть к правой стене на 10°',
              () => _turnToWall(1),
            ),
            _toolbarDivider(),
            _toolbarButton(
              Icons.restart_alt,
              'Сбросить поворот и наклон',
              () => _updateElement(
                element.copyWith(rotation: 0, pitch: 0),
              ),
            ),
            _toolbarDivider(),
            _dimensionStepper('Ш', element.width, (v) => _resizeSelected(width: v)),
            _dimensionStepper('В', element.height, (v) => _resizeSelected(height: v)),
          ],
        ),
    );
  }

  Widget _toolbarButton(IconData icon, String tooltip, VoidCallback onPressed) {
    return IconButton(
      icon: Icon(icon, size: 24),
      tooltip: tooltip,
      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
      padding: EdgeInsets.zero,
      onPressed: onPressed,
    );
  }

  Widget _toolbarDivider() {
    return Container(
      width: 1,
      height: 28,
      margin: const EdgeInsets.symmetric(horizontal: 2),
      color: Colors.white24,
    );
  }

  Widget _dimensionStepper(
    String label,
    double value,
    ValueChanged<double> onChanged,
  ) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          '$label: ${value.toStringAsFixed(2)}',
          style: const TextStyle(fontSize: 12),
        ),
        IconButton(
          icon: const Icon(Icons.remove, size: 20),
          tooltip: 'Уменьшить на 0,05 м',
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          padding: EdgeInsets.zero,
          onPressed: () => onChanged(value - 0.05),
        ),
        IconButton(
          icon: const Icon(Icons.add, size: 20),
          tooltip: 'Увеличить на 0,05 м',
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          padding: EdgeInsets.zero,
          onPressed: () => onChanged(value + 0.05),
        ),
      ],
    );
  }

  Widget _buildModeBanner() {
    final tool = _armedTool!;
    final hint = tool.archetype == PropArchetype.floorLine
        ? 'протяните по полу, чтобы нарисовать'
        : 'коснитесь пола, чтобы поставить';
    return Container(
      color: Colors.black26,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text('Установка: ${tool.label} — $hint'),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close),
            tooltip: 'Завершить установку',
            onPressed: () => setState(() {
              _armedTool = null;
              _drawStart = null;
              _drawCurrent = null;
            }),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    _ensureStage(context);
    final selected = _selectedElement;
    if (_cameraFitPending) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_cameraFitPending) {
          return;
        }
        final renderObject =
            _canvasKey.currentContext?.findRenderObject();
        Size? size;
        if (renderObject is RenderBox) {
          size = renderObject.size;
        }
        if (size == null || size.isEmpty) {
          return;
        }
        setState(() => _fitCameraToGallery(size!));
      });
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) {
          return;
        }
        final renderObject =
            _canvasKey.currentContext?.findRenderObject();
        Size? size;
        if (renderObject is RenderBox) {
          size = renderObject.size;
        }
        if (size == null || size.isEmpty || size == _poseSize) {
          return;
        }
        setState(() => _updatePoseOptics(size!));
      });
    }
    return Scaffold(
      appBar: AppBar(
        title: GestureDetector(
          onTap: _renameStage,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Flexible(
                child: Text(_stage.title, overflow: TextOverflow.ellipsis),
              ),
              if (_targetCount > 0) ...<Widget>[
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: Theme.of(context)
                        .colorScheme
                        .secondaryContainer,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      const Icon(Icons.adjust, size: 14),
                      const SizedBox(width: 4),
                      Text(
                        '$_targetCount',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        actions: <Widget>[
          IconButton(
            icon: Icon(
              Icons.cleaning_services,
              color: _eraserMode ? Colors.orange : null,
            ),
            tooltip: _eraserMode
                ? 'Ластик включён — тап по линии удаляет её'
                : 'Ластик: удалять линии тапом',
            onPressed: () => setState(() {
              _eraserMode = !_eraserMode;
              if (_eraserMode) {
                _armedTool = null;
                _selectedElementId = null;
              }
            }),
          ),
          if (selected != null)
            IconButton(
              icon: const Icon(Icons.delete_outline),
              tooltip: 'Удалить элемент',
              onPressed: _deleteSelected,
            ),
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            tooltip: 'Переименовать',
            onPressed: _renameStage,
          ),
          IconButton(
            icon: const Icon(Icons.description_outlined),
            tooltip: 'Брифинг упражнения',
            onPressed: _editBriefing,
          ),
          IconButton(
            icon: _saving
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.check),
            tooltip: 'Сохранить',
            onPressed: _saving ? null : _save,
          ),
          if (_saved && _stage.elements.isNotEmpty)
            IconButton(
              icon: _exporting
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.picture_as_pdf),
              tooltip: 'Экспорт стейджа в PDF',
              onPressed: _exporting ? null : _exportPdf,
            ),
        ],
      ),
      body: Focus(
        focusNode: _canvasFocus,
        autofocus: true,
        onKeyEvent: _onKeyEvent,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _buildPalette(),
            Expanded(
              child: Column(
              children: <Widget>[
                if (selected != null) _buildSelectionToolbar(selected),
                if (_armedTool != null) _buildModeBanner(),
                Expanded(
                  child: LayoutBuilder(
                    builder: (BuildContext context, BoxConstraints constraints) {
                      final size = constraints.biggest;
                      return Stack(
                  children: <Widget>[
                    Listener(
                  onPointerDown: (PointerDownEvent event) {
                    _pointerDownHit = _hitTestElement(
                      _perspectiveFor(size),
                      event.localPosition,
                    );
                  },
                  onPointerSignal: (PointerSignalEvent event) {
                    if (event is PointerScrollEvent) {
                      final factor = math.exp(-event.scrollDelta.dy / 400);
                      _zoomAt(event.localPosition, _cameraScale * factor);
                    }
                  },
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapUp: (TapUpDetails details) =>
                        _onTapUp(details.localPosition, size),
                    onScaleStart: (ScaleStartDetails details) {
                      if (details.pointerCount >= 2) {
                        setState(() {
                          _pointerDownHit = null;
                          _cameraGesture = true;
                          _cameraStartScale = _cameraScale;
                          _cameraStartFocal = details.localFocalPoint;
                          _cameraStartOffset = _cameraOffset;
                        });
                      } else {
                        _cameraGesture = false;
                        _onPanStart(details.localFocalPoint, size);
                      }
                    },
                    onScaleUpdate: (ScaleUpdateDetails details) {
                      if (_cameraGesture && details.pointerCount >= 2) {
                        setState(() {
                          final newScale =
                              (_cameraStartScale * details.scale).clamp(
                            0.3,
                            4.0,
                          );
                          final ratio = newScale / _cameraStartScale;
                          _cameraScale = newScale;
                          // Только зум вокруг точки старта жеста: перенос
                          // пальцев не двигает галерею.
                          _cameraOffset = _cameraStartFocal -
                              (_cameraStartFocal - _cameraStartOffset) * ratio;
                        });
                      } else if (!_cameraGesture) {
                        _lastDelta = details.focalPointDelta;
                        _onPanUpdate(details.localFocalPoint, size);
                      }
                    },
                    onScaleEnd: (ScaleEndDetails details) {
                      if (_cameraGesture) {
                        setState(() {
                          _cameraGesture = false;
                          _pointerDownHit = null;
                        });
                      } else {
                        _onPanEnd();
                      }
                    },
                    child: Stack(
                      fit: StackFit.expand,
                      children: <Widget>[
                        KeyedSubtree(
                          key: _canvasKey,
                          child: ClipRect(
                            child: CustomPaint(
                              key: const ValueKey('galleryCanvas'),
                              size: size,
                              painter: GalleryPainter3D(
                                elements: _stage.elements,
                                selectedId:
                                    _exporting ? null : _selectedElementId,
                                cameraScale: _cameraScale,
                                cameraOffset: _cameraOffset,
                                previewStart:
                                    _exporting ? null : _drawStart,
                                previewEnd:
                                    _exporting ? null : _drawCurrent,
                                cameraHeight: _poseCamHeight,
                                cameraTilt: _poseTiltDeg,
                                cameraY: _poseCamY,
                                cameraCamX: _poseCamX,
                                cameraYawDeg: _poseYawDeg,
                                cameraFocal: _poseFocal,
                                cameraPrincipalY: _posePrincipal,
                              ),
                            ),
                          ),
                        ),
                        if (_exporting)
                          Positioned.fill(
                            child: ColoredBox(
                              color: Colors.black.withValues(alpha: 0.55),
                              child: const Center(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
                                    CircularProgressIndicator(),
                                    SizedBox(height: 12),
                                    Text('Идёт экспорт…'),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                Positioned(
                    right: 12,
                    bottom: 16,
                    child: Column(
                      children: <Widget>[
                        _zoomButton(Icons.add, 'Приблизить', () {
                          _zoomAt(size.center(Offset.zero), _cameraScale * 1.3);
                        }),
                        _zoomButton(Icons.remove, 'Отдалить', () {
                          _zoomAt(size.center(Offset.zero), _cameraScale / 1.3);
                        }),
                        _zoomButton(Icons.center_focus_strong, 'Вписать галерею', () {
                          setState(() => _fitCameraToGallery(size));
                        }),
                      ],
                    ),
                  ),
                   ],
                 );
               },
             ),
           ),
           const SizedBox(height: 8),
         ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Perspective {
  _Perspective(
    this.size, {
    this.scale = 1.0,
    this.offset = Offset.zero,
    this.depth = camDepth,
    this.camHeight = referenceCamHeight,
    this.tiltDeg = 0,
    this.cameraY,
    this.camX = 0,
    this.yawDeg = 0,
    this.focal,
    this.principalY,
  });

  final Size size;
  final double scale;
  final Offset offset;

  /// Глубина фокуса (точка схода лучей). Печатная камера может отодвигать
  /// её назад, чтобы ближние боковые элементы попали в кадр PDF.
  final double depth;

  /// Высота камеры над полом. Печатный ракурс поднимает её выше уровня
  /// глаз, чтобы барьеры читались «сверху», как в брифингах Атлима.
  final double camHeight;

  /// Наклон камеры вниз от горизонта, градусы. 0 — уровень глаз
  /// (редактор): формулы вырождаются в прежние. Печатный «дрон» — 30–35°.
  final double tiltDeg;

  /// Позиция камеры по y (метры). null — на глубине фокуса (редактор).
  final double? cameraY;

  /// Позиция камеры по x (метры): печатный дрон стоит на оси галереи.
  final double camX;

  /// Рысканье камеры (градусы, + = поворот взгляда вправо).
  final double yawDeg;

  /// Фокусное и главная точка для дрона: screenY = principalY + focal·v/d.
  /// null — калибровка уровня глаз (horizonY + kv·v/d).
  final double? focal;
  final double? principalY;

  /// Высота глаз, на которую откалибровано фокусное расстояние kv.
  static const double referenceCamHeight = 1.7;
  static const double camDepth = 52;
  static const double stageHalfWidth = 6;
  static const double farY = 38.75;
  static const double nearY = 50;

  double get horizonY => size.height * 0.14;
  double get floorNearY => size.height * 0.96;

  /// Позиция камеры по y: явная для «дрона», иначе старая модель.
  double get _camY => cameraY ?? depth;

  /// Наклон вниз и рысканье, радианы.
  double get _tilt => tiltDeg * math.pi / 180;
  double get _sinT => math.sin(_tilt);
  double get _cosT => math.cos(_tilt);
  double get _yaw => yawDeg * math.pi / 180;
  double get _sinW => math.sin(_yaw);
  double get _cosW => math.cos(_yaw);

  /// (d, v, u) точки мира (x, y, z) в системе взгляда: d — вдоль взгляда
  /// (d>0 — перед камерой), v — ниже оси взгляда (вниз на экране),
  /// u — вправо от оси. Рысканье поворачивает мир вокруг камеры.
  (double, double, double) _view(double x, double y, double z) {
    final wx = x - camX;
    final wy = _camY - y;
    final fw = wx * _sinW + wy * _cosW;
    final u = wx * _cosW - wy * _sinW;
    final d = fw * _cosT - (z - camHeight) * _sinT;
    final v = -fw * _sinT - (z - camHeight) * _cosT;
    return (d, v, u);
  }

  /// Фокусное: у дрона задаётся явно, иначе калибровка уровня глаз —
  /// пол на 2 м перед фокусом занимает полосу до floorNearY.
  double get kv => focal ?? (floorNearY - horizonY) * 2 / camHeight;
  double get kx => kv;

  /// Главная точка: у дрона задаётся явно, иначе прежний горизонт.
  double get _principal =>
      principalY ?? horizonY;

  /// Глубина вдоль взгляда для точки пола (ширина/высота в пикселях).
  double depthAt(double x, double y) => _view(x, y, 0).$1;

  Offset floorPoint(double x, double y) {
    final (d, v, u) = _view(x, y, 0);
    final py = _principal + kv * v / d;
    final px = size.width / 2 + kx * u / d;
    return Offset(px * scale + offset.dx, py * scale + offset.dy);
  }

  /// Обратная задача: точка пола под экранным пикселем. Луч из камеры
  /// через пиксель (u, v) в системе взгляда разворачивается в мир.
  /// У наклонного дрона точки пола могут лежать и выше главной точки
  /// (r < 0): луч всё равно бьёт в пол, пока dz > 0, поэтому ограничение
  /// «пол ниже горизонта» действует только для камеры уровня глаз.
  (double, double)? floorFromScreen(Offset point) {
    final p = Offset(
      (point.dx - offset.dx) / scale,
      (point.dy - offset.dy) / scale,
    );
    final u = (p.dx - size.width / 2) / kv;
    final r = (p.dy - _principal) / kv;
    if (tiltDeg <= 0 && r <= 0.0005) {
      return null;
    }
    // Луч (u, 1, r) в системе взгляда → мировое направление.
    final fw = _cosT - r * _sinT;
    final dz = _sinT + r * _cosT;
    final wx = u * _cosW + fw * _sinW;
    final wy = -u * _sinW + fw * _cosW;
    if (dz <= 1e-9) {
      return null;
    }
    final t = camHeight / dz;
    final x = camX + wx * t;
    final y = _camY - wy * t;
    if (y < 0 || y > nearY) {
      return null;
    }
    if (x < -stageHalfWidth || x > stageHalfWidth) {
      return null;
    }
    return (x, y);
  }

  double heightPx(double meters, double d) => kv * meters / d * scale;

  double widthPx(double meters, double d) => kx * meters / d * scale;

  /// Экранная позиция точки, стоящей на полу в (x, y) на высоте z метров.
  /// Честная перспектива: наклонная камера (дрон) либо уровень глаз.
  Offset pointAt(double x, double y, double z) {
    final (d, v, u) = _view(x, y, z);
    final px = size.width / 2 + kx * u / d;
    final py = _principal + kv * v / d;
    return Offset(px * scale + offset.dx, py * scale + offset.dy);
  }

  /// Высота в пикселях отрезка [z; z+meters] на глубине y (по центру).
  double heightPxAt(double meters, double y, double z) {
    final d = _view(0, y, z).$1;
    return (kv * meters / d) * scale;
  }

  double widthScale(double y) => kx / _view(0, y, camHeight).$1 * scale;

  /// 8 углов параллелепипеда (широта x, глубина y, высота z) в экранных координатах.
  /// Порядок: 4 нижних (fl, fr, bl, br), 4 верхних (fl, fr, bl, br).
  List<Offset> box3D(
    double cx,
    double cy,
    double halfW,
    double depth,
    double height,
  ) {
    return <Offset>[
      pointAt(cx - halfW, cy + depth, 0),
      pointAt(cx + halfW, cy + depth, 0),
      pointAt(cx - halfW, cy - depth, 0),
      pointAt(cx + halfW, cy - depth, 0),
      pointAt(cx - halfW, cy + depth, height),
      pointAt(cx + halfW, cy + depth, height),
      pointAt(cx - halfW, cy - depth, height),
      pointAt(cx + halfW, cy - depth, height),
    ];
  }
}

class GalleryPainter3D extends CustomPainter {
  GalleryPainter3D({
    required this.elements,
    required this.selectedId,
    required this.cameraScale,
    required this.cameraOffset,
    this.cameraDepth = _Perspective.camDepth,
    this.cameraHeight = _Perspective.referenceCamHeight,
    this.fitBounds,
    this.previewStart,
    this.previewEnd,
    this.cameraTilt = 0,
    this.cameraY,
    this.cameraCamX = 0,
    this.cameraYawDeg = 0,
    this.cameraFocal,
    this.cameraPrincipalY,
  });

  final List<StageElement> elements;
  final String? selectedId;
  final double cameraScale;
  final Offset cameraOffset;

  /// Глубина фокуса для печати: больше стандартной — шире угол обзора.
  final double cameraDepth;

  /// Высота камеры для печати: выше уровня глаз — барьеры видны сверху.
  final double cameraHeight;

  /// Границы галереи печати: пол, валы, сетка и линия огня строятся по
  /// фактической расстановке элементов. null — редакторский ракурс с
  /// фиксированным коридором.
  final GalleryBounds? fitBounds;
  final (double, double)? previewStart;
  final (double, double)? previewEnd;

  /// Наклон печатной камеры-«дрона» вниз от горизонта, градусы; 0 —
  /// прежний ракурс уровня глаз.
  final double cameraTilt;

  /// Позиция камеры по y: standoff за ближней кромкой галереи.
  final double? cameraY;

  /// Позиция камеры по x и рысканье: дрон в левом переднем углу.
  final double cameraCamX;
  final double cameraYawDeg;

  /// Фокусное и главная точка печатной проекции (PrintCamera.frame).
  final double? cameraFocal;
  final double? cameraPrincipalY;

  GalleryBounds get _bounds => fitBounds ?? GalleryBounds.fallback;

  double get _halfWidth => _bounds.halfWidth;

  double get _farY => _bounds.farEdge;

  /// Ближняя граница рисуемого пола: в редакторе — фиксированная глубина
  /// d = 2 перед фокусом (в дефолте это nearY). В печати — ближняя кромка
  /// галереи, на ней рисуется линия огня.
  double get _nearDrawY =>
      fitBounds == null ? cameraDepth - 2.0 : _bounds.nearEdge;

  /// Точка пола (x, y) в пикселях кадра для текущей позы камеры —
  /// используется тестами для тапов и проверки вписывания галереи.
  Offset floorToScreen(double x, double y, Size size) => _Perspective(
        size,
        scale: cameraScale,
        offset: cameraOffset,
        depth: cameraDepth,
        camHeight: cameraHeight,
        tiltDeg: cameraTilt,
        cameraY: cameraY,
        camX: cameraCamX,
        yawDeg: cameraYawDeg,
        focal: cameraFocal,
        principalY: cameraPrincipalY,
      ).floorPoint(x, y);

  /// Отладка: обратная проекция экранной точки в пол (для тестов).
  (double, double)? debugFloorFromScreen(double x, double y, Size size) =>
      _Perspective(
        size,
        scale: cameraScale,
        offset: cameraOffset,
        depth: cameraDepth,
        camHeight: cameraHeight,
        tiltDeg: cameraTilt,
        cameraY: cameraY,
        camX: cameraCamX,
        yawDeg: cameraYawDeg,
        focal: cameraFocal,
        principalY: cameraPrincipalY,
      ).floorFromScreen(Offset(x, y));

  @override
  void paint(Canvas canvas, Size size) {
    final p = _Perspective(
      size,
      scale: cameraScale,
      offset: cameraOffset,
      depth: cameraDepth,
      camHeight: cameraHeight,
      tiltDeg: cameraTilt,
      cameraY: cameraY,
      camX: cameraCamX,
      yawDeg: cameraYawDeg,
      focal: cameraFocal,
      principalY: cameraPrincipalY,
    );

    final isDrone = cameraTilt > 0;
    // «Дрон»: за дальней кромкой — сплошная трава до верха кадра, без
    // неба; уровень глаз — прежние небо и трава.
    if (isDrone) {
      canvas.drawRect(
        Rect.fromLTWH(0, 0, size.width, size.height),
        Paint()..color = const Color(0xFF52683C),
      );
    } else {
      // небо
      final sky = Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, 0),
          Offset(0, p.horizonY),
          <Color>[const Color(0xFF7FAFD4), const Color(0xFFDCEAF2)],
        );
      canvas.drawRect(
        Rect.fromLTWH(0, 0, size.width, p.horizonY),
        sky,
      );
      _drawClouds(canvas, size, p.horizonY);

      canvas.drawRect(
        Rect.fromLTWH(0, p.horizonY, size.width, size.height - p.horizonY),
        Paint()..color = const Color(0xFF5E6C42),
      );
    }

    final floorPath = Path()
      ..moveTo(
        p.floorPoint(-_halfWidth, _nearDrawY).dx,
        p.floorPoint(-_halfWidth, _nearDrawY).dy,
      )
      ..lineTo(
        p.floorPoint(_halfWidth, _nearDrawY).dx,
        p.floorPoint(_halfWidth, _nearDrawY).dy,
      )
      ..lineTo(
        p.floorPoint(_halfWidth, _farY).dx,
        p.floorPoint(_halfWidth, _farY).dy,
      )
      ..lineTo(
        p.floorPoint(-_halfWidth, _farY).dx,
        p.floorPoint(-_halfWidth, _farY).dy,
      )
      ..close();
    canvas.drawPath(floorPath, Paint()..color = const Color(0xFFA5A19A));
    final floorNear = p.floorPoint(-_halfWidth, _nearDrawY);
    final floorFar = p.floorPoint(-_halfWidth, _farY);
    final grass = Paint()
      ..shader = ui.Gradient.linear(
        floorNear,
        floorFar,
        <Color>[const Color(0xFF6D8C4C), const Color(0xFF52683C)],
      );
    canvas.drawPath(floorPath, grass);

    // текстура газона: тонкие тёмные мазки вдоль глубины
    final grassBlade = Paint()
      ..color = const Color(0xFF4A613A)
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round;
    final seed = math.Random(11);
    for (var i = 0; i < 340; i++) {
      final gx = (seed.nextDouble() * 2 - 1) * _halfWidth;
      final gy = _farY + seed.nextDouble() * (_nearDrawY - _farY);
      final gl = 0.25 + seed.nextDouble() * 0.35;
      final a = p.floorPoint(gx, gy);
      final b = p.floorPoint(gx, gy + gl);
      canvas.drawLine(a, b, grassBlade);
    }

    final gridLine = Paint()
      ..color = Colors.white.withValues(alpha: 0.14)
      ..strokeWidth = 1;
    final gridStep = _bounds.gridStep;
    final gridStart = (_farY / gridStep).ceilToDouble() * gridStep;
    for (double x = -5; x <= 5; x += 1) {
      canvas.drawLine(
        p.floorPoint(x, _farY),
        p.floorPoint(x, _nearDrawY),
        gridLine,
      );
    }
    for (double y = gridStart; y <= _nearDrawY; y += gridStep) {
      canvas.drawLine(
        p.floorPoint(-_halfWidth, y),
        p.floorPoint(_halfWidth, y),
        gridLine,
      );
    }

    // линия огня: белая полоса с жёлтой окантовкой на ближнем крае
    final fl = p.floorPoint(-_halfWidth, _nearDrawY);
    final fr = p.floorPoint(_halfWidth, _nearDrawY);
    final fireLinePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.85)
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(fl, fr, fireLinePaint);
    final fireEdge = Paint()
      ..color = const Color(0xFFF9C74F).withValues(alpha: 0.9)
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(fl, fr, fireEdge);

    final sorted = [...elements]
      ..sort((a, b) => a.position.dy.compareTo(b.position.dy));
    for (final element in sorted) {
      try {
        _drawElement(canvas, p, element);
      } catch (_) {
        // отдельный элемент не должен ронять всю отрисовку сцены
      }
    }

    final start = previewStart;
    final end = previewEnd;
    if (start != null && end != null) {
      final a = p.floorPoint(start.$1, start.$2);
      final b = p.floorPoint(end.$1, end.$2);
      canvas.drawLine(
        a,
        b,
        Paint()
          ..color = Colors.yellowAccent
          ..strokeWidth = 3,
      );
      canvas.drawCircle(a, 4, Paint()..color = Colors.yellowAccent);
      canvas.drawCircle(b, 4, Paint()..color = Colors.yellowAccent);
    }
  }

  void _drawClouds(Canvas canvas, Size size, double horizonY) {
    final cloudPaint = Paint()
      ..color = const Color(0x66FFFFFF)
      ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 6);
    final cloudSeed = math.Random(3);
    for (var i = 0; i < 6; i++) {
      final cx = cloudSeed.nextDouble() * size.width;
      final cy = horizonY * (0.25 + cloudSeed.nextDouble() * 0.55);
      final s = 10 + cloudSeed.nextDouble() * 18;
      canvas.drawCircle(Offset(cx, cy), s, cloudPaint);
      canvas.drawCircle(
        Offset(cx + s * 0.8, cy + s * 0.15),
        s * 0.7,
        cloudPaint,
      );
      canvas.drawCircle(
        Offset(cx - s * 0.75, cy + s * 0.2),
        s * 0.6,
        cloudPaint,
      );
    }
  }

  void _drawElement(Canvas canvas, _Perspective p, StageElement element) {
    final isSelected = element.id == selectedId;
    final spec = element.type;
    final d = p.depthAt(element.position.dx, element.position.dy);
    final base = p.floorPoint(element.position.dx, element.position.dy);

    if (spec.archetype == PropArchetype.floorLine) {
      final rot = element.rotation * math.pi / 180;
      final dx = math.cos(rot) * element.width / 2;
      final dy = math.sin(rot) * element.width / 2;
      final a =
          p.floorPoint(element.position.dx - dx, element.position.dy - dy);
      final b =
          p.floorPoint(element.position.dx + dx, element.position.dy + dy);
      final linePaint = Paint()
        ..color = isSelected ? Colors.orange : spec.color
        ..strokeWidth = isSelected ? 4 : 2.5;
      if (spec == StageElementType.dashedLine) {
        final step = (b - a) / 8;
        for (var i = 0; i < 8; i += 2) {
          canvas.drawLine(a + step * i.toDouble(), a + step * (i + 1), linePaint);
        }
      } else {
        canvas.drawLine(a, b, linePaint);
      }
      if (isSelected) {
        _drawLabel(
          canvas,
          spec.label,
          Offset((a.dx + b.dx) / 2, (a.dy + b.dy) / 2),
        );
      }
      return;
    }

    if (spec.archetype == PropArchetype.stageFrame) {
      _drawStageFrame(canvas, p, element, isSelected);
      return;
    }

    if (spec.archetype == PropArchetype.floorDisc) {
      final radius = math.max(p.widthPx(element.width / 2, d), 3.0);
      canvas.drawCircle(base, radius, Paint()..color = spec.color);
      canvas.drawCircle(
        base,
        radius,
        Paint()
          ..color = Colors.black54
          ..style = PaintingStyle.stroke
          ..strokeWidth = isSelected ? 3 : 1.5,
      );
      if (spec == StageElementType.activatorPad) {
        final tp = TextPainter(
          text: TextSpan(
            text: 'START',
            style: TextStyle(
              color: Colors.white,
              fontSize: math.max(radius * 0.34, 6),
              fontWeight: FontWeight.w700,
            ),
          ),
          textDirection: TextDirection.ltr,
          maxLines: 1,
        )..layout(maxWidth: radius * 2);
        tp.paint(canvas, base - Offset(tp.width / 2, tp.height / 2));
      }
      if (isSelected) {
        _drawLabel(canvas, spec.label, Offset(base.dx, base.dy + radius + 12));
      }
      return;
    }

    final w = math.max(p.widthPx(element.width, d), 6.0);
    final baseBottom = p.pointAt(element.position.dx, element.position.dy, 0);
    final baseTop =
        p.pointAt(element.position.dx, element.position.dy, element.height);
    final h = math.max(baseBottom.dy - baseTop.dy, 8.0);
    final rect = Rect.fromLTWH(base.dx - w / 2, baseBottom.dy - h, w, h);

    final worldRotated =
        element.rotation != 0 && _usesWorldRotation(spec);
    final rotated =
        !worldRotated && (element.rotation != 0 || element.pitch != 0);
    if (rotated) {
      canvas.save();
      canvas.translate(rect.center.dx, rect.center.dy);
      canvas.rotate(element.rotation * math.pi / 180);
      if (element.pitch != 0) {
        final pitchRad = element.pitch * math.pi / 180;
        final cosP = math.cos(pitchRad);
        final scaleX = cosP.abs() < 0.08 ? 0.08 * (cosP < 0 ? -1 : 1) : cosP;
        canvas.scale(scaleX, 1.0);
      }
      canvas.translate(-rect.center.dx, -rect.center.dy);
    }

    switch (spec) {
      case StageElementType.popper:
        _drawPopper(canvas, rect, isSelected, Colors.white);
        break;
      case StageElementType.miniPopper:
        _drawPopper(canvas, rect, isSelected, Colors.white);
        break;
      case StageElementType.popperNs:
        _drawPopper(canvas, rect, isSelected, const Color(0xFFD32F2F));
        break;
      case StageElementType.popperNsMini:
        _drawPopper(canvas, rect, isSelected, const Color(0xFFD32F2F));
        break;
      case StageElementType.ipscStandart:
        _drawIpscStandart(canvas, p, element, isSelected, Colors.white);
        break;
      case StageElementType.nsIpsc:
        _drawIpscStandart(canvas, p, element, isSelected, const Color(0xFFD32F2F));
        break;
      case StageElementType.ipscMini:
        _drawIpscMini(canvas, p, element, isSelected, Colors.white);
        break;
      case StageElementType.nsIpscMini:
        _drawIpscMini(canvas, p, element, isSelected, const Color(0xFFD32F2F));
        break;
      case StageElementType.ipscMikro:
        _drawIpscMini(
          canvas,
          p,
          element,
          isSelected,
          Colors.white,
          cardHeightFactor: 0.20,
        );
        break;
      case StageElementType.ipscStandartStack3:
        _drawIpscStack3D(canvas, rect, p, element, isSelected, 3, true);
        break;
      case StageElementType.ipscStandartStack2:
        _drawIpscStack3D(canvas, rect, p, element, isSelected, 2, true);
        break;
      case StageElementType.ipscMiniStack3:
        _drawIpscStack3D(canvas, rect, p, element, isSelected, 3, false);
        break;
      case StageElementType.ipscMiniStack2:
        _drawIpscStack3D(canvas, rect, p, element, isSelected, 2, false);
        break;
      case StageElementType.moverTarget:
        _drawMoverTarget(canvas, rect, isSelected);
        break;
      case StageElementType.upDownTarget:
        _drawUpDownTarget(canvas, rect, isSelected);
        break;
      case StageElementType.vbBarrel:
        _drawDrum3D(canvas, rect, p, element, isSelected, openTop: false);
        break;
      case StageElementType.vbBarrelOpen:
        _drawDrum3D(canvas, rect, p, element, isSelected, openTop: true);
        break;
      case StageElementType.vbBarrier05:
      case StageElementType.vbBarrierSq05:
      case StageElementType.vbBarrier1:
      case StageElementType.vbBarrier2:
      case StageElementType.vbBarrier3:
        _drawVisualBarrier3D(canvas, rect, p, element, isSelected);
        break;
      case StageElementType.vbPallet:
        _drawVbPallet3D(canvas, rect, p, element, isSelected);
        break;
      case StageElementType.doorWindowSmall:
        _drawDoorWindow3D(canvas, rect, p, element, isSelected);
        break;
      case StageElementType.swingPlatform:
        _drawSwingPlatform3D(canvas, rect, p, element, isSelected);
        break;
      case StageElementType.roundPlate:
        _drawRoundPlate(canvas, rect, isSelected, Colors.white);
        break;
      case StageElementType.roundPlateNs:
        _drawRoundPlate(canvas, rect, isSelected, const Color(0xFFD32F2F));
        break;
      case StageElementType.squarePlate:
        _drawSquarePlate(canvas, rect, isSelected, Colors.white);
        break;
      case StageElementType.squarePlateNs:
        _drawSquarePlate(canvas, rect, isSelected, const Color(0xFFD32F2F));
        break;
      case StageElementType.texasStar:
        _drawTexasStar(canvas, rect, isSelected);
        break;
      case StageElementType.faultLine:
      case StageElementType.stopTape:
      case StageElementType.dashedLine:
      case StageElementType.activatorPad:
      case StageElementType.squareStage:
      case StageElementType.rectStage:
        break;
    }

    if (rotated) {
      canvas.restore();
    }

    if (isSelected) {
      canvas.drawRect(
        rect.inflate(2),
        Paint()
          ..color = Colors.yellow
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
      _drawLabel(canvas, spec.label, Offset(rect.center.dx, rect.top - 14));
    }
  }

  /// Типы, которые рисуются объёмом по мировой геометрии: поворот задан
  /// координатами граней, а не экранным canvas.rotate.
  bool _usesWorldRotation(StageElementType type) {
    switch (type) {
      case StageElementType.vbBarrier05:
      case StageElementType.vbBarrierSq05:
      case StageElementType.vbBarrier1:
      case StageElementType.vbBarrier2:
      case StageElementType.vbBarrier3:
      case StageElementType.vbPallet:
      case StageElementType.doorWindowSmall:
        return true;
      default:
        return false;
    }
  }

  static const Color _cardOutline = Color(0xFF26262B);

  Path _roundedOctagonPath(Rect r, {double corner = 0.18}) {
    final cx = r.width * 0.28;
    final cy = r.height * 0.28;
    final v = <Offset>[
      Offset(r.left + cx, r.top),
      Offset(r.right - cx, r.top),
      Offset(r.right, r.top + cy),
      Offset(r.right, r.bottom - cy),
      Offset(r.right - cx, r.bottom),
      Offset(r.left + cx, r.bottom),
      Offset(r.left, r.bottom - cy),
      Offset(r.left, r.top + cy),
    ];
    final k = corner;
    final path = Path();
    for (var i = 0; i < v.length; i++) {
      final prev = v[(i - 1 + v.length) % v.length];
      final cur = v[i];
      final next = v[(i + 1) % v.length];
      final p1 = Offset.lerp(cur, prev, k)!;
      final p2 = Offset.lerp(cur, next, k)!;
      if (i == 0) {
        path.moveTo(p1.dx, p1.dy);
      } else {
        path.lineTo(p1.dx, p1.dy);
      }
      path.quadraticBezierTo(cur.dx, cur.dy, p2.dx, p2.dy);
    }
    path.close();
    return path;
  }

  void _ipscWoodLegs3D(
    Canvas canvas,
    _Perspective p,
    double x,
    double y, {
    required double legHalf,
    required double topZ,
    double barZ = 0,
  }) {
    final ws = p.widthScale(y);
    final slatFill = Paint()..color = const Color(0xFFD9B98A);
    final slatEdge = Paint()
      ..color = const Color(0xFF9A7B52)
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.008 * ws, 0.6);
    final slatShade = Paint()
      ..color = const Color(0xFFB99767)
      ..strokeWidth = math.max(0.010 * ws, 0.8);
    final base = Paint()
      ..color = _cardOutline
      ..strokeWidth = math.max(0.020 * ws, 1.6)
      ..strokeCap = StrokeCap.round;
    final slatW = math.max(0.035 * ws, 3.0);

    void board(Offset a, Offset b) {
      final dir = b - a;
      final len = dir.distance;
      final n = len == 0 ? const Offset(0, 1) : Offset(-dir.dy, dir.dx) / len;
      final half = slatW / 2;
      final path = Path()
        ..moveTo(a.dx + n.dx * half, a.dy + n.dy * half)
        ..lineTo(b.dx + n.dx * half, b.dy + n.dy * half)
        ..lineTo(b.dx - n.dx * half, b.dy - n.dy * half)
        ..lineTo(a.dx - n.dx * half, a.dy - n.dy * half)
        ..close();
      canvas.drawPath(path, slatFill);
      canvas.drawPath(path, slatEdge);
    }

    board(p.pointAt(x - legHalf, y, 0), p.pointAt(x - legHalf, y, topZ));
    board(p.pointAt(x + legHalf, y, 0), p.pointAt(x + legHalf, y, topZ));
    canvas.drawLine(
      p.pointAt(x - legHalf, y, topZ * 0.36),
      p.pointAt(x - legHalf, y, topZ * 0.50),
      slatShade,
    );
    canvas.drawLine(
      p.pointAt(x + legHalf, y, topZ * 0.36),
      p.pointAt(x + legHalf, y, topZ * 0.50),
      slatShade,
    );

    if (barZ <= 0) return;
    canvas.drawLine(p.pointAt(x - legHalf, y, barZ), p.pointAt(x + legHalf, y, barZ), base);
    canvas.drawLine(p.pointAt(x - legHalf, y, 0), p.pointAt(x - legHalf, y, barZ), base);
    canvas.drawLine(p.pointAt(x + legHalf, y, 0), p.pointAt(x + legHalf, y, barZ), base);
  }


  /// Точка лицевой карточки IPSC в мировых координатах: lx — смещение от
  /// оси в долях полуширины карточки, zNorm — высота от низа до верха
  /// карточки (0..1). Карточка строится в плоскости элемента с учётом его
  /// поворота, поэтому всегда сходится с ногами при любом ракурсе.
  Offset _ipscCardPoint(
    _Perspective p,
    double x,
    double y,
    double rotation, {
    required double halfW,
    required double botZ,
    required double topZ,
    required double lx,
    required double zNorm,
  }) {
    final r = rotation * math.pi / 180;
    final wx = lx * halfW;
    return p.pointAt(
      x + wx * math.cos(r),
      y + wx * math.sin(r),
      botZ + (topZ - botZ) * zNorm,
    );
  }

  /// Силуэт картонной мишени IPSC Classic — восьмиугольник 450×570 мм:
  /// верхняя и нижняя грани 150 мм, срезы плеч до 190 мм от верха,
  /// боковые грани до 380 мм от верха.
  Path _ipscSilhouettePath(
    _Perspective p,
    double x,
    double y,
    double rotation, {
    required double halfW,
    required double botZ,
    required double topZ,
  }) {
    const edgeHalfW = 75 / 225;
    const shoulderZn = 380 / 570;
    const sideBotZn = 190 / 570;
    const outline = <(double, double)>[
      (-edgeHalfW, 1.0),
      (edgeHalfW, 1.0),
      (1.0, shoulderZn),
      (1.0, sideBotZn),
      (edgeHalfW, 0.0),
      (-edgeHalfW, 0.0),
      (-1.0, sideBotZn),
      (-1.0, shoulderZn),
    ];
    final path = Path();
    for (var i = 0; i < outline.length; i++) {
      final pt = _ipscCardPoint(
        p,
        x,
        y,
        rotation,
        halfW: halfW,
        botZ: botZ,
        topZ: topZ,
        lx: outline[i].$1,
        zNorm: outline[i].$2,
      );
      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
      } else {
        path.lineTo(pt.dx, pt.dy);
      }
    }
    path.close();
    return path;
  }

  /// Прямоугольная зона на карточке (координаты в долях полуширины и
  /// высоты карточки), спроецированная в перспективе.
  Path _ipscZonePath(
    _Perspective p,
    double x,
    double y,
    double rotation, {
    required double halfW,
    required double botZ,
    required double topZ,
    required double lx0,
    required double lx1,
    required double z0,
    required double z1,
  }) {
    Offset at(double lx, double zNorm) => _ipscCardPoint(
          p,
          x,
          y,
          rotation,
          halfW: halfW,
          botZ: botZ,
          topZ: topZ,
          lx: lx,
          zNorm: zNorm,
        );
    return Path()
      ..moveTo(at(lx0, z0).dx, at(lx0, z0).dy)
      ..lineTo(at(lx1, z0).dx, at(lx1, z0).dy)
      ..lineTo(at(lx1, z1).dx, at(lx1, z1).dy)
      ..lineTo(at(lx0, z1).dx, at(lx0, z1).dy)
      ..close();
  }

  /// Замкнутый контур из сплошных отрезков, разбитый на пунктир:
  /// длина штриха [unit], разрыв — столько же; точки контура уже
  /// спроецированы, поэтому спроецированной длины хватает.
  static Path _dashedPath(Path source, {required double unit}) {
    final dash = math.max(unit, 0.8);
    final path = Path();
    for (final metric in source.computeMetrics()) {
      final len = metric.length;
      final step = dash * 2;
      for (var s = 0.0; s < len; s += step) {
        path.addPath(
          metric.extractPath(s, math.min(s + dash, len)),
          Offset.zero,
        );
      }
    }
    return path;
  }

  void _drawIpscStandart(
    Canvas canvas,
    _Perspective p,
    StageElement element,
    bool isSelected,
    Color fill,
  ) {
    final x = element.position.dx;
    final y = element.position.dy;
    final halfW = element.width / 2;
    final h = element.height;

    // Карточка 450×570 мм: на всю ширину элемента, высота по пропорции.
    final cardHalf = halfW;
    final cardH = element.width * 570 / 450;
    final cardTopZ = h * 0.98;
    final cardBotZ = math.max(h * 0.14, cardTopZ - cardH);
    final zoneStroke = math.max(0.018 * p.widthScale(y), 0.7);

    // Стойка как на фото: боковины вровень с краями карточки.
    final legHalf = cardHalf * 0.96;
    final barZ = h * 0.12;

    _ipscWoodLegs3D(
      canvas,
      p,
      x,
      y,
      legHalf: legHalf,
      topZ: cardBotZ + h * 0.12,
      barZ: barZ,
    );

    final card = _ipscSilhouettePath(
      p,
      x,
      y,
      element.rotation,
      halfW: cardHalf,
      botZ: cardBotZ,
      topZ: cardTopZ,
    );
    canvas.drawPath(card, Paint()..color = fill);
    final cardPxW = p.widthPx(cardHalf * 2, p.depthAt(x, y));
    if (cardPxW > 90) {
      Offset mm(double xMm, double zMm) => _ipscCardPoint(
            p,
            x,
            y,
            element.rotation,
            halfW: cardHalf,
            botZ: cardBotZ,
            topZ: cardTopZ,
            lx: xMm / 225,
            zNorm: 1 - zMm / 570,
          );
      Path mmPath(List<(double, double)> pts) {
        final path = Path();
        for (var i = 0; i < pts.length; i++) {
          final pt = mm(pts[i].$1, pts[i].$2);
          if (i == 0) {
            path.moveTo(pt.dx, pt.dy);
          } else {
            path.lineTo(pt.dx, pt.dy);
          }
        }
        path.close();
        return path;
      }
      final zones = <Path>[
        // Appendix B2. A — «гробик» 150×325: верх 50 мм на 25-й, бока
        // ±75 до 335-й, низ 100 мм на 350-й (всё в мм от верха).
        mmPath([
          (-25, 25), (25, 25), (75, 190), (75, 335),
          (50, 350), (-50, 350), (-75, 335), (-75, 190),
        ]),
        // C — 300×450: верх 150 мм на 25-й, бока ±150 до 275-й,
        // диагонали к низу 150 мм на 450-й.
        mmPath([
          (-75, 25), (75, 25), (150, 190), (150, 275),
          (75, 450), (-75, 450), (-150, 275), (-150, 190),
        ]),
      ];
      final perf = Paint()
        ..color = _cardOutline
        ..style = PaintingStyle.stroke
        ..strokeWidth = zoneStroke;
      for (final zonePath in zones) {
        canvas.drawPath(_dashedPath(zonePath, unit: zoneStroke), perf);
      }

      // Буквы зон D C A C D на средней линии (285 мм от верха).
      final fontSize = (cardPxW / 450 * 40).clamp(9.0, 24.0);
      void letter(String s, double xMm) {
        final tp = TextPainter(
          text: TextSpan(
            text: s,
            style: TextStyle(
              fontSize: fontSize,
              fontWeight: FontWeight.w700,
              color: _cardOutline,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        final pt = mm(xMm, 285);
        tp.paint(canvas, pt - Offset(tp.width / 2, tp.height / 2));
      }
      letter('D', -187.5);
      letter('C', -112.5);
      letter('A', 0);
      letter('C', 112.5);
      letter('D', 187.5);
    }
    canvas.drawPath(
      card,
      Paint()
        ..color = const Color(0xFF141414)
        ..style = PaintingStyle.stroke
        ..strokeWidth = isSelected
            ? math.max(0.02 * p.widthScale(y), 2.5)
            : math.max(0.012 * p.widthScale(y), 0.8),
    );
  }

  void _drawIpscMini(
    Canvas canvas,
    _Perspective p,
    StageElement element,
    bool isSelected,
    Color fill, {
    double cardHeightFactor = 0.34,
  }) {
    final x = element.position.dx;
    final y = element.position.dy;
    final halfW = element.width / 2;
    final h = element.height;
    final cardBotZ = h * (1 - cardHeightFactor);
    // Пропорции карточки 450×570: полуширина = высота_карточки · 450/570 / 2.
    final cardW = math.min(halfW, h * cardHeightFactor * 450 / 570 / 2);

    _ipscWoodLegs3D(
      canvas,
      p,
      x,
      y,
      legHalf: halfW * 0.80,
      topZ: cardBotZ,
      barZ: h * 0.12,
    );

    final card = _ipscSilhouettePath(
      p,
      x,
      y,
      element.rotation,
      halfW: cardW,
      botZ: cardBotZ,
      topZ: h,
    );
    canvas.drawPath(card, Paint()..color = fill);
    canvas.drawPath(
      card,
      Paint()
        ..color = const Color(0xFF141414)
        ..style = PaintingStyle.stroke
        ..strokeWidth = isSelected
            ? math.max(0.02 * p.widthScale(y), 2.0)
            : math.max(0.012 * p.widthScale(y), 0.8),
    );
  }



  void _drawPopper(
    Canvas canvas,
    Rect rect,
    bool isSelected,
    Color fill,
  ) {
    final cx = rect.center.dx;
    final headR = rect.width * 0.30;
    final headC = Offset(cx, rect.top + headR);
    final neckW = rect.width * 0.42;
    final baseH = rect.height * 0.10;
    final bodyTop = headC.dy + headR * 0.5;
    final body = Rect.fromLTWH(
      cx - neckW / 2,
      bodyTop,
      neckW,
      rect.bottom - baseH - bodyTop,
    );
    final baseW = rect.width * 0.55;
    final base = Rect.fromLTWH(
      cx - baseW / 2,
      rect.bottom - baseH,
      baseW,
      baseH,
    );
    final head = Path()
      ..addOval(Rect.fromCircle(center: headC, radius: headR));
    final shape = Path.combine(
      PathOperation.union,
      head,
      Path.combine(
        PathOperation.union,
        Path()..addRect(body),
        Path()..addRect(base),
      ),
    );
    canvas.drawPath(shape, Paint()..color = fill);
    canvas.drawPath(
      shape,
      Paint()
        ..color = _cardOutline
        ..style = PaintingStyle.stroke
        ..strokeWidth = isSelected ? 2.5 : 1.2,
    );
  }

  void _drawRoundPlate(
    Canvas canvas,
    Rect rect,
    bool isSelected,
    Color fill,
  ) {
    final r = rect.width / 2;
    final center = Offset(rect.center.dx, rect.top + r);
    final baseH = rect.height * 0.16;
    final baseW = rect.width * 0.55;
    final base = Rect.fromLTWH(
      rect.center.dx - baseW / 2,
      rect.bottom - baseH,
      baseW,
      baseH,
    );
    canvas.drawRect(base, Paint()..color = _cardOutline);
    canvas.drawCircle(center, r, Paint()..color = fill);
    canvas.drawCircle(
      center,
      r,
      Paint()
        ..color = _cardOutline
        ..style = PaintingStyle.stroke
        ..strokeWidth = isSelected ? 3 : math.max(rect.width * 0.08, 1.2),
    );
  }

  void _drawTexasStar(Canvas canvas, Rect rect, bool isSelected) {
    final starR = rect.width * 0.34;
    final plateR = starR * 0.36;
    final cy = rect.top + starR + plateR;
    final cx = rect.center.dx;
    final spoke = Paint()
      ..color = _cardOutline
      ..strokeWidth = math.max(rect.width * 0.03, 1.2);
    canvas.drawLine(
      Offset(cx, cy),
      Offset(cx, rect.bottom),
      spoke,
    );
    final baseH = math.max(rect.height * 0.025, 2.0);
    canvas.drawRect(
      Rect.fromLTWH(
        cx - rect.width * 0.17,
        rect.bottom - baseH,
        rect.width * 0.34,
        baseH,
      ),
      Paint()..color = _cardOutline,
    );
    final plateCenters = <Offset>[
      for (var i = 0; i < 5; i++)
        Offset(
          cx + starR * math.cos(-math.pi / 2 + i * 2 * math.pi / 5),
          cy + starR * math.sin(-math.pi / 2 + i * 2 * math.pi / 5),
        ),
    ];
    for (final plateC in plateCenters) {
      canvas.drawLine(Offset(cx, cy), plateC, spoke);
    }
    canvas.drawCircle(Offset(cx, cy), plateR * 0.5, Paint()..color = _cardOutline);
    for (final plateC in plateCenters) {
      canvas.drawCircle(plateC, plateR, Paint()..color = Colors.white);
      canvas.drawCircle(
        plateC,
        plateR,
        Paint()
          ..color = _cardOutline
          ..style = PaintingStyle.stroke
          ..strokeWidth = isSelected ? 2 : 1.2,
      );
    }
  }

  void _drawSquarePlate(Canvas canvas, Rect rect, bool isSelected, Color fill) {
    final side = rect.width;
    final plate = Rect.fromLTWH(rect.left, rect.top, side, side);
    final baseH = rect.height * 0.16;
    final baseW = rect.width * 0.55;
    final base = Rect.fromLTWH(
      rect.center.dx - baseW / 2,
      rect.bottom - baseH,
      baseW,
      baseH,
    );
    canvas.drawRect(base, Paint()..color = _cardOutline);
    canvas.drawRect(plate, Paint()..color = fill);
    canvas.drawRect(
      plate,
      Paint()
        ..color = _cardOutline
        ..style = PaintingStyle.stroke
        ..strokeWidth = isSelected ? 3 : math.max(rect.width * 0.10, 1.5),
    );
  }

  void _drawMoverTarget(Canvas canvas, Rect rect, bool isSelected) {
    final cx = rect.center.dx;
    final pivot = Offset(cx, rect.top + rect.height * 0.58);
    const plateColors = <Color>[
      Color(0xFFF2EDE3),
      Color(0xFFC9B78C),
      Color(0xFFE8DCC0),
      Color(0xFFD9C7A0),
    ];
    final armR = rect.width * 0.34;
    final octW = rect.width * 0.20;
    final octH = rect.width * 0.26;
    final spoke = Paint()
      ..color = _cardOutline
      ..strokeWidth = math.max(rect.width * 0.012, 1);
    final outline = Paint()
      ..color = _cardOutline
      ..style = PaintingStyle.stroke
      ..strokeWidth = isSelected ? 1.5 : 1;
    final plateRects = <Rect>[
      for (final deg in <double>[-150, -118, -80, -42])
        Rect.fromCenter(
          center: Offset(
            pivot.dx + armR * math.cos(deg * math.pi / 180),
            pivot.dy + armR * math.sin(deg * math.pi / 180),
          ),
          width: octW,
          height: octH,
        ),
    ];
    for (final plateRect in plateRects) {
      canvas.drawLine(pivot, plateRect.center, spoke);
    }
    for (var i = 0; i < plateRects.length; i++) {
      final shape = _roundedOctagonPath(plateRects[i], corner: 0.14);
      canvas.drawPath(shape, Paint()..color = plateColors[i]);
      canvas.drawPath(shape, outline);
    }
    final armEnd1 = Offset(cx - rect.width * 0.17, pivot.dy + rect.height * 0.15);
    final armEnd2 = Offset(cx + rect.width * 0.17, pivot.dy + rect.height * 0.15);
    canvas.drawLine(armEnd1, Offset(cx + rect.width * 0.07, pivot.dy + rect.height * 0.02), spoke);
    canvas.drawLine(armEnd2, Offset(cx - rect.width * 0.07, pivot.dy + rect.height * 0.02), spoke);
    final weightW = rect.width * 0.055;
    canvas.drawRect(
      Rect.fromCenter(center: armEnd1, width: weightW, height: weightW),
      Paint()..color = _cardOutline,
    );
    canvas.drawRect(
      Rect.fromCenter(center: armEnd2, width: weightW, height: weightW),
      Paint()..color = _cardOutline,
    );
    canvas.drawLine(pivot, Offset(cx, rect.bottom - rect.height * 0.04), spoke);
    final baseH = math.max(rect.height * 0.025, 2.0);
    canvas.drawRect(
      Rect.fromLTWH(
        cx - rect.width * 0.15,
        rect.bottom - baseH,
        rect.width * 0.30,
        baseH,
      ),
      Paint()..color = _cardOutline,
    );
    final arcRect = Rect.fromLTWH(
      cx - rect.width * 0.30,
      rect.top + rect.height * 0.05,
      rect.width * 0.58,
      rect.height * 0.26,
    );
    final arcPaint = Paint()
      ..color = _cardOutline
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(rect.width * 0.018, 1.2);
    const startAngle = math.pi + math.pi / 12;
    const sweepAngle = 2 * math.pi / 3;
    const endAngle = startAngle + sweepAngle;
    final dotR = math.max(rect.width * 0.008, 1.0);
    for (final t in <double>[0.18, 0.38, 0.58, 0.78]) {
      final theta = startAngle + sweepAngle * t;
      final dot = Offset(
        arcRect.center.dx + arcRect.width / 2 * math.cos(theta),
        arcRect.center.dy + arcRect.height / 2 * math.sin(theta),
      );
      canvas.drawCircle(dot, dotR, arcPaint);
    }
    final end = Offset(
      arcRect.center.dx + arcRect.width / 2 * math.cos(endAngle),
      arcRect.center.dy + arcRect.height / 2 * math.sin(endAngle),
    );
    final dir = Offset(-math.sin(endAngle), math.cos(endAngle));
    final barbLen = rect.width * 0.05;
    for (final phi in <double>[math.pi / 6, -math.pi / 6]) {
      final rotated = Offset(
        dir.dx * math.cos(phi) - dir.dy * math.sin(phi),
        dir.dx * math.sin(phi) + dir.dy * math.cos(phi),
      );
      canvas.drawLine(end, end - rotated * (barbLen / rotated.distance), arcPaint);
    }
  }


  void _drawUpDownTarget(Canvas canvas, Rect rect, bool isSelected) {
    final cx = rect.center.dx;
    const plateColors = <Color>[
      Color(0xFFC9B78C),
      Color(0xFFCFD8DC),
      Color(0xFFF2EDE3),
    ];
    final octW = rect.width * 0.30;
    final octH = octW * 1.7;
    final outline = Paint()
      ..color = _cardOutline
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final centerY = rect.top + rect.height * 0.28;
    final spacing = octH * 0.55;
    final plateRects = <Rect>[
      for (var i = 0; i < plateColors.length; i++)
        Rect.fromCenter(
          center: Offset(cx, centerY + i * spacing),
          width: octW,
          height: octH,
        ),
    ];
    for (var i = 0; i < plateRects.length; i++) {
      final ghost = i < plateRects.length - 1;
      final fill = ghost
          ? plateColors[i].withValues(alpha: 0.75)
          : plateColors[i];
      final shape = _roundedOctagonPath(plateRects[i], corner: 0.12);
      canvas.drawPath(shape, Paint()..color = fill);
      canvas.drawPath(shape, outline);
    }
    final bottomRect = plateRects.last;
    final arrowX = cx + rect.width * 0.42;
    final arrowPaint = Paint()
      ..color = _cardOutline
      ..strokeWidth = math.max(rect.width * 0.015, 1);
    final yTop = rect.top + rect.height * 0.05;
    final yBottom = bottomRect.bottom + rect.height * 0.04;
    final tick = octW * 0.22;
    canvas.drawLine(Offset(arrowX, yTop), Offset(arrowX, yBottom), arrowPaint);
    canvas.drawLine(
      Offset(arrowX - tick, yTop),
      Offset(arrowX + tick, yTop),
      arrowPaint,
    );
    canvas.drawLine(
      Offset(arrowX - tick, yBottom),
      Offset(arrowX + tick, yBottom),
      arrowPaint,
    );
    final standTop = bottomRect.bottom + rect.height * 0.02;
    canvas.drawLine(
      Offset(cx, standTop),
      Offset(cx, rect.bottom - rect.height * 0.05),
      arrowPaint,
    );
    canvas.drawLine(
      Offset(cx, rect.bottom - rect.height * 0.05),
      Offset(cx - rect.width * 0.14, rect.bottom),
      arrowPaint,
    );
    canvas.drawLine(
      Offset(cx, rect.bottom - rect.height * 0.05),
      Offset(cx + rect.width * 0.14, rect.bottom),
      arrowPaint,
    );
  }

  /// Декорация «стена с окном»: объёмная чёрная полупрозрачная стена,
  /// проём окна оставлен прозрачным — сквозь него виден стейдж.
  void _drawDoorWindow3D(
    Canvas canvas,
    Rect rect,
    _Perspective p,
    StageElement element,
    bool isSelected,
  ) {
    final x = element.position.dx;
    final y = element.position.dy;
    final halfW = element.width / 2;
    final depth = math.max(element.width * 0.03, 0.075);
    final h = element.height;

    final rot = element.rotation * math.pi / 180;
    final cosR = math.cos(rot);
    final sinR = math.sin(rot);

    Offset world(double lx, double ly, double z) => p.pointAt(
          x + (lx * cosR - ly * sinR),
          y + (lx * sinR + ly * cosR),
          z,
        );

    // Проём окна — те же пропорции, что в плоской отрисовке: по ширине
    // 38–62%, по высоте 56–69% от пола (31–44% от верха стены).
    final winLx = -element.width * 0.12;
    final winRx = element.width * 0.12;
    final winZb = h * 0.56;
    final winZt = h * 0.69;

    final frame = Paint()
      ..color = const Color(0xFF2B2F34)
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.035 * p.widthScale(y), 1.1);

    final camX = p.camX;
    final camY = p.cameraY ?? p.depth;

    (double, double) rotNormal(double nx, double ny) =>
        (nx * cosR - ny * sinR, nx * sinR + ny * cosR);

    bool facesCamera((double, double) n, double lx, double ly) {
      final cx = x + (lx * cosR - ly * sinR);
      final cy = y + (lx * sinR + ly * cosR);
      return n.$1 * (camX - cx) + n.$2 * (camY - cy) > 0;
    }

    Path quad(Offset a, Offset b, Offset c, Offset d) => Path()
      ..moveTo(a.dx, a.dy)
      ..lineTo(b.dx, b.dy)
      ..lineTo(c.dx, c.dy)
      ..lineTo(d.dx, d.dy)
      ..close();

    Color shade(double k) => Color.fromARGB(
          150,
          (0x14 * k).round(),
          (0x16 * k).round(),
          (0x1A * k).round(),
        );

    void drawWallFace({
      required double wl,
      required double wr,
      required double zb,
      required double zt,
      required Offset Function(double lx, double z) at,
    }) {
      // Стена собирается из четырёх панелей в локальных координатах:
      // левый простенок, правый простенок, подоконная и надоконная части.
      void panel(double l0, double l1, double z0, double z1, double k) {
        final path = quad(at(l0, z0), at(l1, z0), at(l1, z1), at(l0, z1));
        canvas.drawPath(path, Paint()..color = shade(k));
        canvas.drawPath(path, frame);
      }

      panel(-halfW, wl, 0, h, 0.74);
      panel(wr, halfW, 0, h, 0.80);
      panel(wl, wr, 0, zb, 0.68);
      panel(wl, wr, zt, h, 0.97);
    }

    // Вертикальные грани: перед/зад с проёмом, торцы глухие.
    final walls = <((double, double), (double, double), bool, double)>[
      (rotNormal(0, 1), (0, depth), true, 0.97),
      (rotNormal(0, -1), (0, -depth), true, 0.68),
      (rotNormal(1, 0), (halfW, 0), false, 0.80),
      (rotNormal(-1, 0), (-halfW, 0), false, 0.74),
    ];

    for (final wall in walls) {
      if (!facesCamera(wall.$1, wall.$2.$1, wall.$2.$2)) {
        continue;
      }
      if (wall.$3) {
        final front = wall.$1.$2 > 0;
        final ly = front ? depth : -depth;
        Offset at(double lx, double z) => world(lx, ly, z);
        drawWallFace(
          wl: front ? winLx : -winRx,
          wr: front ? winRx : -winLx,
          zb: winZb,
          zt: winZt,
          at: at,
        );
      } else {
        final lx = wall.$2.$1;
        Offset at(double t, double z) => world(lx, t, z);
        final path = quad(
          at(-depth, 0),
          at(depth, 0),
          at(depth, h),
          at(-depth, h),
        );
        canvas.drawPath(path, Paint()..color = shade(wall.$4));
        canvas.drawPath(path, frame);
      }
    }

    // Верхняя крышка видна всегда: камера выше препятствий.
    final top = quad(
      world(-halfW, depth, h),
      world(halfW, depth, h),
      world(halfW, -depth, h),
      world(-halfW, -depth, h),
    );
    canvas.drawPath(top, Paint()..color = shade(1.0));
    canvas.drawPath(top, frame);

    if (isSelected) {
      canvas.drawRect(
        rect.inflate(2),
        Paint()
          ..color = Colors.yellow
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
      _drawLabel(
        canvas,
        element.type.label,
        Offset(rect.center.dx, rect.top - 14),
      );
    }
  }

  void _drawSwingPlatform3D(
    Canvas canvas,
    Rect rect,
    _Perspective p,
    StageElement element,
    bool isSelected,
  ) {
    final x = element.position.dx;
    final y = element.position.dy;
    final halfW = element.width / 2;
    final depth = element.width / 3;

    final flB = p.pointAt(x - halfW * 0.8, y + depth, 0);
    final frB = p.pointAt(x + halfW * 0.8, y + depth, 0);
    final blB = p.pointAt(x - halfW, y - depth, 0);
    final brB = p.pointAt(x + halfW, y - depth, 0);

    final steelDark = Paint()
      ..color = const Color(0xFF202024)
      ..strokeWidth = math.max(0.05 * p.widthScale(y), 1.2)
      ..strokeCap = StrokeCap.round;
    final steelBack = Paint()
      ..color = const Color(0xFF4A4A52)
      ..strokeWidth = math.max(0.04 * p.widthScale(y), 1.0)
      ..strokeCap = StrokeCap.round;
    final chainColor = Paint()
      ..color = const Color(0xFF5B5B66)
      ..strokeWidth = math.max(0.022 * p.widthScale(y), 0.8)
      ..strokeCap = StrokeCap.round;

    final mastTopZ = element.height;
    final flT = p.pointAt(x - halfW * 0.8, y + depth, mastTopZ);
    final frT = p.pointAt(x + halfW * 0.8, y + depth, mastTopZ);
    final blT = p.pointAt(x - halfW, y - depth, mastTopZ);
    final brT = p.pointAt(x + halfW, y - depth, mastTopZ);

    canvas.drawLine(blB, blT, steelBack);
    canvas.drawLine(brB, brT, steelBack);
    canvas.drawLine(blB, flB, steelDark);
    canvas.drawLine(brB, frB, steelDark);
    canvas.drawLine(flB, frB, steelDark);

    canvas.drawLine(flB, flT, steelDark);
    canvas.drawLine(frB, frT, steelDark);


    final platZ = element.height * 0.42;
    final platHalf = halfW * 0.72;
    final pFl = p.pointAt(x - platHalf, y + depth * 0.6, platZ);
    final pFr = p.pointAt(x + platHalf, y + depth * 0.6, platZ);
    final pBl = p.pointAt(x - platHalf, y - depth * 0.6, platZ);
    final pBr = p.pointAt(x + platHalf, y - depth * 0.6, platZ);
    final platTh = element.height * 0.05;
    final pFlT = p.pointAt(x - platHalf, y + depth * 0.6, platZ + platTh);
    final pFrT = p.pointAt(x + platHalf, y + depth * 0.6, platZ + platTh);
    final pBlT = p.pointAt(x - platHalf, y - depth * 0.6, platZ + platTh);
    final pBrT = p.pointAt(x + platHalf, y - depth * 0.6, platZ + platTh);

    canvas.drawLine(blT, pBl, chainColor);
    canvas.drawLine(brT, pBr, chainColor);
    canvas.drawLine(flT, pFl, chainColor);
    canvas.drawLine(frT, pFr, chainColor);

    final slabFront = Path()
      ..moveTo(pFlT.dx, pFlT.dy)
      ..lineTo(pFrT.dx, pFrT.dy)
      ..lineTo(pFr.dx, pFr.dy)
      ..lineTo(pFl.dx, pFl.dy)
      ..close();
    canvas.drawPath(slabFront, Paint()..color = const Color(0xFFC8892A));
    final slabTop = Path()
      ..moveTo(pFlT.dx, pFlT.dy)
      ..lineTo(pFrT.dx, pFrT.dy)
      ..lineTo(pBrT.dx, pBrT.dy)
      ..lineTo(pBlT.dx, pBlT.dy)
      ..close();
    canvas.drawPath(slabTop, Paint()..color = const Color(0xFFE8A731));
    canvas.drawPath(slabTop, Paint()..color = const Color(0xFF141414)..style = PaintingStyle.stroke..strokeWidth = 1);
    canvas.drawPath(slabFront, Paint()..color = const Color(0xFF141414)..style = PaintingStyle.stroke..strokeWidth = 1);

    final plankPaint = Paint()
      ..color = const Color(0xFFB8811C)
      ..strokeWidth = 1;
    for (var i = 1; i < 4; i++) {
      final t = i / 4;
      final a = Offset(
        pFlT.dx + (pBlT.dx - pFlT.dx) * t,
        pFlT.dy + (pBlT.dy - pFlT.dy) * t,
      );
      final b = Offset(
        pFrT.dx + (pBrT.dx - pFrT.dx) * t,
        pFrT.dy + (pBrT.dy - pFrT.dy) * t,
      );
      canvas.drawLine(a, b, plankPaint);
    }

    if (isSelected) {
      canvas.drawRect(
        rect.inflate(2),
        Paint()
          ..color = Colors.yellow
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
      _drawLabel(canvas, element.type.label, Offset(rect.center.dx, rect.top - 14));
    }
  }


  void _drawIpscStack3D(
    Canvas canvas,
    Rect rect,
    _Perspective p,
    StageElement element,
    bool isSelected,
    int count,
    bool isStandart,
  ) {
    final x = element.position.dx;
    final y = element.position.dy;
    final halfW = element.width / 2;
    final legHalf = halfW * 0.86;
    final cardsTop = element.height * 0.12;
    final cardsBot = element.height * 0.98;
    final plateH = (cardsBot - cardsTop) / count;

    _ipscWoodLegs3D(
      canvas,
      p,
      x,
      y,
      legHalf: legHalf,
      topZ: cardsTop + plateH * 0.40,
      barZ: element.height * 0.05,
    );
    final cardHalf = halfW * 0.92;

    final outline = Paint()
      ..color = const Color(0xFF141414)
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.012 * p.widthScale(y), 0.8);

    for (var i = 0; i < count; i++) {
      final zB = cardsTop + plateH * i;
      final zT = zB + plateH;
      final card = _ipscSilhouettePath(
        p,
        x,
        y,
        element.rotation,
        halfW: cardHalf,
        botZ: zB,
        topZ: zT,
      );
      canvas.drawPath(card, Paint()..color = Colors.white);
      canvas.drawPath(card, outline);

      if (isStandart && count == 3) {
        final zone = _ipscZonePath(
          p,
          x,
          y,
          element.rotation,
          halfW: cardHalf,
          botZ: zB,
          topZ: zT,
          lx0: -0.25,
          lx1: 0.25,
          z0: 0.40,
          z1: 0.66,
        );
        canvas.drawPath(
          zone,
          Paint()
            ..color = Colors.black38
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.8,
        );
      }
    }

    if (isSelected) {
      canvas.drawRect(
        rect.inflate(2),
        Paint()
          ..color = Colors.yellow
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
      _drawLabel(canvas, element.type.label, Offset(rect.center.dx, rect.top - 14));
    }
  }

  void _drawDrum3D(
    Canvas canvas,
    Rect rect,
    _Perspective p,
    StageElement element,
    bool isSelected, {
    required bool openTop,
  }) {
    final x = element.position.dx;
    final y = element.position.dy;
    final r = element.width / 2;
    final h = element.height;
    final outline = Paint()
      ..color = const Color(0xFF141414)
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.012 * p.widthScale(y), 0.9);

    final leftPx = p.pointAt(x - r, y, 0).dx;
    final rightPx = p.pointAt(x + r, y, 0).dx;
    final topPx = p.pointAt(x, y, h).dy;
    final bottomPx = p.pointAt(x, y, 0).dy;
    final radiusPx = (rightPx - leftPx) / 2;
    final ryPx = radiusPx * 0.32;

    final bodyRect = Rect.fromLTWH(
      leftPx,
      topPx + ryPx,
      rightPx - leftPx,
      math.max(bottomPx - topPx - ryPx, 0),
    );
    final bodyPaint = Paint()
      ..shader = ui.Gradient.linear(
        Offset(leftPx, 0),
        Offset(rightPx, 0),
        <Color>[const Color(0xFF244B78), const Color(0xFF2E5E96), const Color(0xFF1D3F66)],
        <double>[0.0, 0.5, 1.0],
      );
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        bodyRect,
        topLeft: Radius.circular(radiusPx * 0.18),
        topRight: Radius.circular(radiusPx * 0.18),
        bottomLeft: Radius.circular(radiusPx * 0.18),
        bottomRight: Radius.circular(radiusPx * 0.18),
      ),
      bodyPaint,
    );

    for (final zFrac in <double>[0.30, 0.74]) {
      final zy = p.pointAt(x, y, h * zFrac).dy;
      canvas.drawLine(
        Offset(leftPx, zy),
        Offset(rightPx, zy),
        Paint()..color = Colors.black38,
      );
    }

    final centerX = (leftPx + rightPx) / 2;
    final topCenter = Offset(centerX, topPx + ryPx);
    final topEllipse = Rect.fromCenter(
      center: topCenter,
      width: radiusPx * 2,
      height: ryPx * 2,
    );
    canvas.drawOval(
      topEllipse,
      Paint()..color = openTop ? const Color(0xFF14141A) : const Color(0xFF3D74B4),
    );
    canvas.drawOval(topEllipse, outline);

    final bottomCenter = Offset(centerX, bottomPx - ryPx);
    canvas.drawOval(
      Rect.fromCenter(
        center: bottomCenter,
        width: radiusPx * 2,
        height: ryPx * 2,
      ),
      bodyPaint,
    );

    canvas.drawRRect(
      RRect.fromRectAndCorners(
        bodyRect,
        topLeft: Radius.circular(radiusPx * 0.18),
        topRight: Radius.circular(radiusPx * 0.18),
        bottomLeft: Radius.circular(radiusPx * 0.18),
        bottomRight: Radius.circular(radiusPx * 0.18),
      ),
      outline,
    );

    if (isSelected) {
      canvas.drawRect(
        Rect.fromLTWH(leftPx - 2, topPx - 2, rightPx - leftPx + 4, bottomPx - topPx + 4),
        Paint()
          ..color = Colors.yellow
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
      _drawLabel(canvas, element.type.label, Offset(centerX, rect.top - 14));
    }
  }

  
  void _drawVisualBarrier3D(
    Canvas canvas,
    Rect rect,
    _Perspective p,
    StageElement element,
    bool isSelected,
  ) {
    final x = element.position.dx;
    final y = element.position.dy;
    final halfW = element.width / 2;
    final depth = math.max(element.width * 0.03, 0.075);
    final h = element.height;

    final rot = element.rotation * math.pi / 180;
    final cosR = math.cos(rot);
    final sinR = math.sin(rot);

    Offset world(double lx, double ly, double z) => p.pointAt(
          x + (lx * cosR - ly * sinR),
          y + (lx * sinR + ly * cosR),
          z,
        );

    // Углы основания: перед-лево, перед-право, зад-лево, зад-право.
    final bFl = world(-halfW, depth, 0);
    final bFr = world(halfW, depth, 0);
    final bBl = world(-halfW, -depth, 0);
    final bBr = world(halfW, -depth, 0);
    final tFl = world(-halfW, depth, h);
    final tFr = world(halfW, depth, h);
    final tBl = world(-halfW, -depth, h);
    final tBr = world(halfW, -depth, h);

    final frame = Paint()
      ..color = const Color(0xFF2B2F34)
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.035 * p.widthScale(y), 1.1);

    // Камера в мировых координатах (см. _Perspective).
    final camX = p.camX;
    final camY = p.cameraY ?? p.depth;

    (double, double) rotNormal(double nx, double ny) =>
        (nx * cosR - ny * sinR, nx * sinR + ny * cosR);

    bool facesCamera((double, double) n, double lx, double ly) {
      final cx = x + (lx * cosR - ly * sinR);
      final cy = y + (lx * sinR + ly * cosR);
      return n.$1 * (camX - cx) + n.$2 * (camY - cy) > 0;
    }

    Path quad(Offset a, Offset b, Offset c, Offset d) => Path()
      ..moveTo(a.dx, a.dy)
      ..lineTo(b.dx, b.dy)
      ..lineTo(c.dx, c.dy)
      ..lineTo(d.dx, d.dy)
      ..close();

    Color shade(double k) => Color.fromARGB(
          150,
          (0x14 * k).round(),
          (0x16 * k).round(),
          (0x1A * k).round(),
        );

    // (нормаль, локальный центр, затенение, путь) вертикальных граней.
    final walls = <((double, double), (double, double), double, Path)>[
      (
        rotNormal(0, 1),
        (0, depth),
        0.97,
        quad(bFl, bFr, tFr, tFl),
      ),
      (
        rotNormal(0, -1),
        (0, -depth),
        0.68,
        quad(bBl, bBr, tBr, tBl),
      ),
      (
        rotNormal(1, 0),
        (halfW, 0),
        0.80,
        quad(bFr, bBr, tBr, tFr),
      ),
      (
        rotNormal(-1, 0),
        (-halfW, 0),
        0.74,
        quad(bFl, bBl, tBl, tFl),
      ),
    ];

    // Полупрозрачные грани с отсечением невидимых: при повороте «вперёд»
    // видна длинная боковая грань, а не стеклянный силуэт.
    for (final wall in walls) {
      if (!facesCamera(wall.$1, wall.$2.$1, wall.$2.$2)) {
        continue;
      }
      canvas.drawPath(wall.$4, Paint()..color = shade(wall.$3));
      canvas.drawPath(wall.$4, frame);
    }

    // Верхняя крышка видна всегда: камера выше препятствий.
    final top = quad(tFl, tFr, tBr, tBl);
    canvas.drawPath(top, Paint()..color = shade(1.0));
    canvas.drawPath(top, frame);

    // След на полу: заливка + заметный контур, чтобы повёрнутая стена
    // читалась как декорация с площадью, а не как одинокий «столб».
    final foot = Path()
      ..moveTo(bFl.dx, bFl.dy)
      ..lineTo(bFr.dx, bFr.dy)
      ..lineTo(bBr.dx, bBr.dy)
      ..lineTo(bBl.dx, bBl.dy)
      ..close();
    canvas.drawPath(
      foot,
      Paint()..color = const Color(0xFF39404A).withValues(alpha: 0.30),
    );
    canvas.drawPath(
      foot,
      Paint()
        ..color = const Color(0xFF39404A).withValues(alpha: 0.8)
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(0.045 * p.widthScale(y), 2.2)
        ..strokeJoin = StrokeJoin.miter,
    );

    if (isSelected) {
      canvas.drawRect(
        rect.inflate(2),
        Paint()
          ..color = Colors.yellow
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
      _drawLabel(canvas, element.type.label, Offset(rect.center.dx, rect.top - 14));
    }
  }


  void _drawVbPallet3D(
    Canvas canvas,
    Rect rect,
    _Perspective p,
    StageElement element,
    bool isSelected,
  ) {
    final x = element.position.dx;
    final y = element.position.dy;
    final halfW = element.width / 2;
    final h = element.height;
    final depth = element.width * 0.05;
    final outline = Paint()
      ..color = const Color(0xFF141414)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;

    final rot = element.rotation * math.pi / 180;
    final cosR = math.cos(rot);
    final sinR = math.sin(rot);

    Offset world(double lx, double ly, double z) => p.pointAt(
          x + (lx * cosR - ly * sinR),
          y + (lx * sinR + ly * cosR),
          z,
        );

    final plank = Paint()..color = const Color(0xFFC9A66B);
    final plankDark = Paint()..color = const Color(0xFF9A7C48);
    final plankBack = Paint()..color = const Color(0xB48A6A42);
    final nPlanks = 4;
    final plankH = h / nPlanks;
    final gap = plankH * 0.12;

    // Камера в мировых координатах (см. _Perspective).
    final camX = p.camX;
    final camY = p.cameraY ?? p.depth;
    // Торец sign*halfW и фронт видны, если их нормаль повёрнута к камере.
    final sideDot = cosR * (camX - x) + sinR * (camY - y);
    final sideVisible = sideDot > 0;
    final frontVisible = -sinR * (camX - x) + cosR * (camY - y) > 0;

    void plankRow(double sy, Paint color, double z0, double z1) {
      final a = world(-halfW, sy, z0);
      final b = world(halfW, sy, z0);
      final c = world(halfW, sy, z1);
      final d = world(-halfW, sy, z1);
      final face = Path()
        ..moveTo(a.dx, a.dy)
        ..lineTo(b.dx, b.dy)
        ..lineTo(c.dx, c.dy)
        ..lineTo(d.dx, d.dy)
        ..close();
      canvas.drawPath(face, color);
      canvas.drawPath(face, outline);
    }

    void sideFace(double lx, Paint color) {
      final a = world(lx, -depth, 0);
      final b = world(lx, depth, 0);
      final c = world(lx, depth, h);
      final d = world(lx, -depth, h);
      final face = Path()
        ..moveTo(a.dx, a.dy)
        ..lineTo(b.dx, b.dy)
        ..lineTo(c.dx, c.dy)
        ..lineTo(d.dx, d.dy)
        ..close();
      canvas.drawPath(face, color);
      canvas.drawPath(face, outline);
    }

    for (var i = 0; i < nPlanks; i++) {
      final z0 = i * plankH + gap / 2;
      final z1 = (i + 1) * plankH - gap / 2;
      if (frontVisible) {
        plankRow(depth, plank, z0, z1);
      } else {
        plankRow(-depth, plankBack, z0, z1);
      }
    }

    // Боковая грань: рисуем только повёрнутую к камере.
    sideFace(sideVisible ? halfW : -halfW, plankDark);

    final legDepth = depth * 2.2;
    for (final t in <double>[-0.36, 0.0, 0.36]) {
      final bx = halfW * 2 * t;
      final b1 = world(bx - halfW * 0.06, legDepth, 0);
      final b2 = world(bx + halfW * 0.06, legDepth, 0);
      final b3 = world(bx + halfW * 0.06, legDepth, h * 0.12);
      final b4 = world(bx - halfW * 0.06, legDepth, h * 0.12);
      final foot = Path()
        ..moveTo(b1.dx, b1.dy)
        ..lineTo(b2.dx, b2.dy)
        ..lineTo(b3.dx, b3.dy)
        ..lineTo(b4.dx, b4.dy)
        ..close();
      canvas.drawPath(foot, plankDark);
      canvas.drawPath(foot, outline);
    }

    if (isSelected) {
      canvas.drawRect(
        rect.inflate(2),
        Paint()
          ..color = Colors.yellow
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
      _drawLabel(canvas, element.type.label, Offset(rect.center.dx, rect.top - 14));
    }
  }

  void _drawStageFrame(
    Canvas canvas,
    _Perspective p,
    StageElement element,
    bool isSelected,
  ) {
    final rot = element.rotation * math.pi / 180;
    final cosR = math.cos(rot);
    final sinR = math.sin(rot);
    final hw = element.width / 2;
    final hh = element.height / 2;
    Offset corner(double lx, double ly) => p.floorPoint(
          element.position.dx + (lx * cosR - ly * sinR),
          element.position.dy + (lx * sinR + ly * cosR),
        );
    final c0 = corner(-hw, -hh);
    final c1 = corner(hw, -hh);
    final c2 = corner(hw, hh);
    final c3 = corner(-hw, hh);
    final paint = Paint()
      ..color = element.type.color
      ..style = PaintingStyle.stroke
      ..strokeWidth = isSelected ? 4 : 2.5
      ..strokeJoin = StrokeJoin.miter;
    final frame = Path()
      ..moveTo(c0.dx, c0.dy)
      ..lineTo(c1.dx, c1.dy)
      ..lineTo(c2.dx, c2.dy)
      ..lineTo(c3.dx, c3.dy)
      ..close();
    canvas.drawPath(frame, paint);
    if (isSelected) {
      canvas.drawPath(
        frame,
        Paint()
          ..color = Colors.yellow
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
      final top = c0.dy < c1.dy ? c0 : c1;
      _drawLabel(
        canvas,
        element.type.label,
        Offset((c0.dx + c1.dx + c2.dx + c3.dx) / 4, top.dy - 14),
      );
    }
  }

  void _drawLabel(Canvas canvas, String text, Offset at) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          backgroundColor: Colors.black87,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, at - Offset(tp.width / 2, tp.height));
  }

  @override
  bool shouldRepaint(covariant GalleryPainter3D oldDelegate) =>
      oldDelegate.elements != elements ||
      oldDelegate.selectedId != selectedId ||
      oldDelegate.cameraScale != cameraScale ||
      oldDelegate.cameraOffset != cameraOffset ||
      oldDelegate.previewStart != previewStart ||
      oldDelegate.previewEnd != previewEnd;
}

/// Иконка пропа в палитре: суб-кадр точного 3D-рендера GalleryPainter3D
/// с одним пропом в центре (камера-дрон по центру, наклон ~32°).
class _PropIconPainter extends CustomPainter {
  _PropIconPainter({
    required this.type,
    required this.standoff,
    required this.camHeight,
    required this.focal,
    required this.principal,
  });

  final StageElementType type;
  final double standoff;
  final double camHeight;
  final double focal;
  final double principal;

  @override
  void paint(Canvas canvas, Size size) {
    final element = StageElement(
      id: 'icon',
      type: type,
      position: const Offset(0, 45),
      width: type.width,
      height: type.height,
    );
    final bounds = GalleryBounds.of([element]);
    final (standoff, camHeight, focal, principal) =
        _EditorScreenState.iconCameraPose(type);
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    GalleryPainter3D(
      elements: [element],
      selectedId: null,
      cameraScale: 1.0,
      cameraOffset: Offset.zero,
      cameraDepth: standoff,
      cameraHeight: camHeight,
      fitBounds: bounds,
      cameraTilt: PrintCamera.printTilt(
        elements: [element],
        bounds: bounds,
      ).tiltDeg,
      cameraY: bounds.nearEdge + standoff,
      cameraFocal: focal,
      cameraPrincipalY: principal,
    ).paint(canvas, size);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _PropIconPainter oldDelegate) =>
      oldDelegate.type != type;
}
