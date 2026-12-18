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

  static Future<bool> export(Stage stage, Uint8List snapshotPng) async {
    final font = await loadTitleFont();
    final doc = buildDocument(stage, snapshotPng, font);
    final bytes = await doc.save();
    return pdfSaver(bytes, _fileName(stage));
  }

  /// Одна альбомная страница A4: только картинка галереи без полей,
  /// без текстового описания.
  @visibleForTesting
  static pw.Document buildDocument(
    Stage stage,
    Uint8List snapshotPng,
    pw.Font titleFont,
  ) {
    final doc = pw.Document();
    final pageFormat = PdfPageFormat.a4.landscape;
    final image = pw.MemoryImage(snapshotPng);
    final pngW = _pngWidth(snapshotPng).toDouble();
    final pngH = _pngHeight(snapshotPng).toDouble();
    if (pngW <= 0 || pngH <= 0) {
      throw Exception('Некорректный PNG снапшота канваса');
    }
    final fitted = fitBriefingImageSize(pngW, pngH, pageFormat);
    doc.addPage(
      pw.Page(
        pageFormat: pageFormat,
        margin: const pw.EdgeInsets.all(0),
        build: (pw.Context context) => pw.Center(
          child: pw.Image(
            image,
            width: fitted.width,
            height: fitted.height,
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

  /// Подгонка картинки под альбомную страницу A4 без полей.
  @visibleForTesting
  static ({double width, double height}) fitBriefingImageSize(
    double imgW,
    double imgH,
    PdfPageFormat pageFormat,
  ) {
    final pageW = pageFormat.width - pageFormat.marginLeft - pageFormat.marginRight;
    final availH = pageFormat.height -
        pageFormat.marginTop -
        pageFormat.marginBottom;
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
