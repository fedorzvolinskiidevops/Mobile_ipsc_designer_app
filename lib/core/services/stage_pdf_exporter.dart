import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../models/stage.dart';
import 'pdf_saver.dart';

class StagePdfExporter {
  StagePdfExporter._();

  static const String _fontAsset = 'assets/fonts/Roboto-Bold.ttf';

  @visibleForTesting
  static const List<String> briefingLabels = <String>[
    'Вид упражнения',
    'Минимум выстрелов',
    'Максимум очков',
    'Мишени',
    'Положение оружия',
    'Стартовое положение',
    'Процедура выполнения',
    'Старт по',
    'Угол безопасности',
  ];

  static List<String> _briefingValues(StageBriefing briefing) => <String>[
        briefing.exerciseKind,
        briefing.minShots,
        briefing.maxPoints,
        briefing.targets,
        briefing.weaponPosition,
        briefing.startPosition,
        briefing.procedure,
        briefing.startSignal,
        briefing.safetyAngle,
      ];

  static Future<void> export(Stage stage, Uint8List snapshotPng) async {
    final font = await loadTitleFont();
    final doc = buildDocument(stage, snapshotPng, font);
    final bytes = await doc.save();
    await pdfSaver(bytes, _fileName(stage));
  }

  @visibleForTesting
  static pw.Document buildDocument(
    Stage stage,
    Uint8List snapshotPng,
    pw.Font titleFont,
  ) {
    final doc = pw.Document();
    final pageFormat = PdfPageFormat.a4.landscape;
    final image = pw.MemoryImage(snapshotPng);
    final font = titleFont;
    final pngW = _pngWidth(snapshotPng).toDouble();
    final pngH = _pngHeight(snapshotPng).toDouble();
    if (pngW <= 0 || pngH <= 0) {
      throw Exception('Некорректный PNG снапшота канваса');
    }
    final fitted = fitImageSize(pngW, pngH, pageFormat);
    final briefingFitted = fitBriefingImageSize(pngW, pngH, PdfPageFormat.a4);
    doc.addPage(
      pw.Page(
        pageFormat: pageFormat,
        build: (pw.Context context) => pw.Center(
          child: pw.Column(
            mainAxisSize: pw.MainAxisSize.min,
            children: <pw.Widget>[
              pw.Text(
                stage.title,
                maxLines: 1,
                style: pw.TextStyle(
                  font: font,
                  fontSize: 18,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.SizedBox(height: 10),
              pw.Image(image, width: fitted.width, height: fitted.height),
            ],
          ),
        ),
      ),
    );
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (pw.Context context) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: <pw.Widget>[
            pw.Text(
              stage.title,
              maxLines: 1,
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
                width: briefingFitted.width,
                height: briefingFitted.height,
              ),
            ),
            pw.SizedBox(height: 16),
            pw.Expanded(
              child: pw.Column(
                mainAxisAlignment: pw.MainAxisAlignment.spaceEvenly,
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: <pw.Widget>[
                  for (final (index, label) in briefingLabels.indexed)
                    _briefingRow(
                      '${index + 1}. $label',
                      _briefingValues(stage.briefing)[index],
                      font,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    return doc;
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

  @visibleForTesting
  static ({double width, double height}) fitImageSize(
    double imgW,
    double imgH,
    PdfPageFormat pageFormat,
  ) {
    // PdfPageFormat.a4 carries marginAll = 2 cm on every side; the image must
    // fit the remaining area, not width/height minus a small custom inset.
    // A vertical pw.Column silently drops children that exceed the page
    // content height, so the fit must stay strictly inside those margins.
    const titleH = 28.0;
    const gapH = 10.0;
    final pageW = pageFormat.width - pageFormat.marginLeft - pageFormat.marginRight;
    final availH =
        pageFormat.height - pageFormat.marginTop - pageFormat.marginBottom - titleH - gapH;
    final ratio = imgW / imgH;
    double w = pageW;
    double h = w / ratio;
    if (h > availH) {
      h = availH;
      w = h * ratio;
    }
    return (width: w, height: h);
  }

  /// Подгонка фото под портретную страницу брифинга: сверху заголовок,
  /// снизу 9 строк брифинга, всё должно уместиться в поля A4.
  @visibleForTesting
  static ({double width, double height}) fitBriefingImageSize(
    double imgW,
    double imgH,
    PdfPageFormat pageFormat,
  ) {
    const titleH = 28.0;
    const gap1 = 10.0;
    const gap2 = 16.0;
    const rowsH = 9 * 24.0;
    final pageW = pageFormat.width - pageFormat.marginLeft - pageFormat.marginRight;
    final availH = pageFormat.height -
        pageFormat.marginTop -
        pageFormat.marginBottom -
        titleH -
        gap1 -
        gap2 -
        rowsH;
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
