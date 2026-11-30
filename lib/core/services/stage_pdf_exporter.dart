import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../models/stage.dart';
import 'pdf_saver.dart';

class StagePdfExporter {
  StagePdfExporter._();

  static Future<void> export(Stage stage, Uint8List snapshotPng) async {
    final doc = pw.Document();
    final pageFormat = PdfPageFormat.a4.landscape;
    final image = pw.MemoryImage(snapshotPng);
    final imgW = _pngWidth(snapshotPng);
    final imgH = _pngHeight(snapshotPng);

    final pageW = pageFormat.width - 40;
    final pageH = pageFormat.height - 40;
    final titleH = 34.0;
    final availH = pageH - titleH;
    final ratio = imgW / imgH;
    double w = pageW;
    double h = w / ratio;
    if (h > availH) {
      h = availH;
      w = h * ratio;
    }

    doc.addPage(
      pw.Page(
        pageFormat: pageFormat,
        build: (pw.Context context) => pw.Center(
          child: pw.Column(
            mainAxisSize: pw.MainAxisSize.min,
            children: <pw.Widget>[
              pw.Text(
                stage.title,
                style: pw.TextStyle(
                  fontSize: 18,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.SizedBox(height: 10),
              pw.Image(image, width: w, height: h),
            ],
          ),
        ),
      ),
    );

    final bytes = await doc.save();
    await pdfSaver(bytes, _fileName(stage));
  }

  static String _fileName(Stage stage) =>
      'stage-${stage.title.replaceAll(RegExp(r'[^\w\-а-яА-ЯёЁ]+'), '_')}.pdf';

  static int _pngWidth(Uint8List bytes) =>
      (bytes[16] << 24) | (bytes[17] << 16) | (bytes[18] << 8) | bytes[19];

  static int _pngHeight(Uint8List bytes) =>
      (bytes[20] << 24) | (bytes[21] << 16) | (bytes[22] << 8) | bytes[23];
}
