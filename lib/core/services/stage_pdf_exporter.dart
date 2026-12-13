import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../models/stage.dart';
import '../models/stage_element.dart';
import 'pdf_saver.dart';

class StagePdfExporter {
  StagePdfExporter._();

  static const String _fontAsset = 'assets/fonts/Roboto-Bold.ttf';

  @visibleForTesting
  static const List<String> briefingLabels = <String>[
    'Вид упражнения',
    'Минимум выстрелов',
    'Максимум очков',
    'Зачетных попаданий',
    'Мишени',
    'Положение оружия',
    'Стартовое положение',
    'Процедура выполнения',
    'Старт по',
    'Угол безопасности',
  ];

  /// Значение поля «Мишени»: ручное из брифинга, иначе автосводка по галерее.
  @visibleForTesting
  static String effectiveTargets(Stage stage) {
    final manual = stage.briefing.targets.trim();
    if (manual.isNotEmpty) {
      return manual;
    }
    return stageTargetsSummary(stage.elements);
  }

  /// Значение «Зачетных попаданий»: ручное из брифинга, иначе сумма
  /// всех мишеней галереи (кроме NS / NO SHOOT и разметки).
  @visibleForTesting
  static String effectiveScoringHits(Stage stage) {
    final manual = stage.briefing.scoringHits.trim();
    if (manual.isNotEmpty) {
      return manual;
    }
    final count = scoringHitsCount(stage.elements);
    return count > 0 ? '$count' : '';
  }

  static List<String> _briefingValues(Stage stage) => <String>[
        stage.briefing.exerciseKind,
        stage.briefing.minShots,
        stage.briefing.maxPoints,
        effectiveScoringHits(stage),
        effectiveTargets(stage),
        stage.briefing.weaponPosition,
        stage.briefing.startPosition,
        stage.briefing.procedure,
        stage.briefing.startSignal,
        stage.briefing.safetyAngle,
      ];

  /// Заголовок упражнения: с кодом — «Упражнение 1 «C4»», иначе название.
  @visibleForTesting
  static String briefingTitle(Stage stage) {
    final code = stage.briefing.exerciseCode.trim();
    return code.isEmpty ? stage.title : 'Упражнение ${stage.title} «$code»';
  }

  static Future<bool> export(Stage stage, Uint8List snapshotPng) async {
    final font = await loadTitleFont();
    final doc = buildDocument(stage, snapshotPng, font);
    final bytes = await doc.save();
    return pdfSaver(bytes, _fileName(stage));
  }

  /// Одна страница A4 в стиле брифингов Атлима: заголовок с кодом
  /// упражнения, картинка галереи, таблица брифинга, MAS-блок и подпись
  /// «Применяется ускоренный подсчет очков» над нижним колонтитулом.
  @visibleForTesting
  static pw.Document buildDocument(
    Stage stage,
    Uint8List snapshotPng,
    pw.Font titleFont,
  ) {
    final doc = pw.Document();
    final pageFormat = PdfPageFormat.a4;
    final image = pw.MemoryImage(snapshotPng);
    final font = titleFont;
    final pngW = _pngWidth(snapshotPng).toDouble();
    final pngH = _pngHeight(snapshotPng).toDouble();
    if (pngW <= 0 || pngH <= 0) {
      throw Exception('Некорректный PNG снапшота канваса');
    }
    final fitted = fitBriefingImageSize(pngW, pngH, pageFormat);
    final briefing = stage.briefing;
    final title = briefingTitle(stage);
    doc.addPage(
      pw.Page(
        pageFormat: pageFormat,
        build: (pw.Context context) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: <pw.Widget>[
            pw.Text(
              title,
              maxLines: 2,
              textAlign: pw.TextAlign.center,
              style: pw.TextStyle(
                font: font,
                fontSize: 18,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
            pw.SizedBox(height: 10),
            pw.Center(
              child: pw.Image(
                image,
                width: fitted.width,
                height: fitted.height,
              ),
            ),
            pw.SizedBox(height: 16),
            for (final (index, label) in briefingLabels.indexed)
              _briefingRow('${index + 1}. $label', _briefingValues(stage)[index], font),
            if (briefing.hasMasBlock) ...<pw.Widget>[
              pw.SizedBox(height: 14),
              pw.Text(
                'Для карабина с ручным перезаряжением',
                style: pw.TextStyle(
                  font: font,
                  fontSize: 12,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.SizedBox(height: 4),
              _briefingRow(
                'Минимум выстрелов',
                briefing.masMinShots,
                font,
              ),
              _briefingRow('Максимум очков', briefing.masMaxPoints, font),
              _briefingRow(
                'Зачетных попаданий',
                briefing.masScoringHits,
                font,
              ),
              _briefingRow(
                'Максимум очков (MAS)',
                briefing.masMaxPointsMas,
                font,
              ),
            ],
            pw.Spacer(),
            if (briefing.rapidScoring) ...<pw.Widget>[
              pw.Container(
                height: 1,
                color: PdfColors.grey400,
              ),
              pw.SizedBox(height: 6),
              pw.Text(
                'Применяется ускоренный подсчет очков',
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(font: font, fontSize: 10),
              ),
              pw.SizedBox(height: 10),
            ],
            _matchFooter(stage.matchInfo, font),
          ],
        ),
      ),
    );
    return doc;
  }

  static pw.Widget _matchFooter(MatchInfo info, pw.Font font) {
    final style = pw.TextStyle(font: font, fontSize: 9);
    final parts = <String>[
      if (info.dates.isNotEmpty) info.dates,
      if (info.city.isNotEmpty) info.city,
    ];
    final left = info.title.isEmpty ? '' : info.title;
    final right = parts.join(' / ');
    if (left.isEmpty && right.isEmpty) {
      return pw.SizedBox();
    }
    return pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: <pw.Widget>[
        pw.Expanded(child: pw.Text(left, style: style)),
        pw.Expanded(
          child: pw.Text(right, textAlign: pw.TextAlign.end, style: style),
        ),
      ],
    );
  }

  static pw.Widget _briefingRow(String label, String value, pw.Font font) {
    final style = pw.TextStyle(font: font, fontSize: 12);
    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: <pw.Widget>[
        pw.Text('$label:', style: style),
        pw.SizedBox(width: 6),
        if (value.isEmpty)
          pw.Expanded(
            child: pw.Container(
              height: 14,
              margin: const pw.EdgeInsets.only(top: 4),
              decoration: const pw.BoxDecoration(
                border: pw.Border(
                  bottom: pw.BorderSide(color: PdfColors.black, width: 0.5),
                ),
              ),
            ),
          )
        else
          pw.Expanded(child: pw.Text(value, style: style)),
      ],
    );
  }

  @visibleForTesting
  static Future<pw.Font> loadTitleFont() async {
    final data = await rootBundle.load(_fontAsset);
    return pw.Font.ttf(data);
  }

  /// Подгонка фото под портретную страницу: сверху заголовок,
  /// ниже картинка, затем 10 строк брифинга, всё внутри полей A4.
  @visibleForTesting
  static ({double width, double height}) fitBriefingImageSize(
    double imgW,
    double imgH,
    PdfPageFormat pageFormat,
  ) {
    const titleH = 28.0;
    const gap1 = 10.0;
    const gap2 = 16.0;
    const rowsH = 10 * 24.0;
    const footerH = 60.0;
    final pageW = pageFormat.width - pageFormat.marginLeft - pageFormat.marginRight;
    final availH = pageFormat.height -
        pageFormat.marginTop -
        pageFormat.marginBottom -
        titleH -
        gap1 -
        gap2 -
        rowsH -
        footerH;
    final ratio = imgW / imgH;
    double w = pageW;
    double h = w / ratio;
    if (h > availH) {
      h = availH;
      w = h * ratio;
    }
    return (width: w, height: h);
  }

  static String _fileName(Stage stage) =>
      'stage-${stage.title.replaceAll(RegExp(r'[^\w\-а-яА-ЯёЁ]+'), '_')}.pdf';

  static int _pngWidth(Uint8List bytes) =>
      (bytes[16] << 24) | (bytes[17] << 16) | (bytes[18] << 8) | bytes[19];

  static int _pngHeight(Uint8List bytes) =>
      (bytes[20] << 24) | (bytes[21] << 16) | (bytes[22] << 8) | bytes[23];
}
