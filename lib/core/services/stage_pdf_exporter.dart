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
    return doc;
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

  static String _fileName(Stage stage) =>
      'stage-${stage.title.replaceAll(RegExp(r'[^\w\-а-яА-ЯёЁ]+'), '_')}.pdf';

  static int _pngWidth(Uint8List bytes) =>
      (bytes[16] << 24) | (bytes[17] << 16) | (bytes[18] << 8) | bytes[19];

  static int _pngHeight(Uint8List bytes) =>
      (bytes[20] << 24) | (bytes[21] << 16) | (bytes[22] << 8) | bytes[23];
}
