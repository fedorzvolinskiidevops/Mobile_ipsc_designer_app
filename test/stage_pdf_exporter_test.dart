import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as im;
import 'package:mobile_ipsc_designer_app/core/models/stage.dart';
import 'package:mobile_ipsc_designer_app/core/services/stage_pdf_exporter.dart';
import 'package:pdf/pdf.dart';

Uint8List makePng(int w, int h) {
  final img = im.Image(width: w, height: h);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      img.setPixelRgba(x, y, (x * 255) ~/ w, (y * 255) ~/ h, 128, 255);
    }
  }
  return Uint8List.fromList(im.encodePng(img));
}

String inflateAllStreams(List<int> pdf) {
  final bytes = pdf is Uint8List ? pdf : Uint8List.fromList(pdf);
  const marker = 0x73; // 's'
  final out = BytesBuilder();
  var i = 0;
  while (true) {
    var idx = -1;
    for (var j = i; j < bytes.length - 6; j++) {
      if (bytes[j] == marker &&
          bytes[j + 1] == 0x74 && // 't'
          bytes[j + 2] == 0x72 && // 'r'
          bytes[j + 3] == 0x65 && // 'e'
          bytes[j + 4] == 0x61 && // 'a'
          bytes[j + 5] == 0x6d) {
        idx = j;
        break;
      }
    }
    if (idx < 0) break;
    var start = idx + 6;
    if (start < bytes.length && bytes[start] == 0x0d) start++;
    if (start < bytes.length && bytes[start] == 0x0a) start++;
    var end = -1;
    for (var j = start; j < bytes.length - 8; j++) {
      if (bytes[j] == 0x65 &&
          bytes[j + 1] == 0x6e &&
          bytes[j + 2] == 0x64 &&
          bytes[j + 3] == 0x73 &&
          bytes[j + 4] == 0x74 &&
          bytes[j + 5] == 0x72 &&
          bytes[j + 6] == 0x65 &&
          bytes[j + 7] == 0x61) {
        end = j;
        break;
      }
    }
    if (end < 0) break;
    try {
      out.add(ZLibDecoder().convert(bytes.sublist(start, end)));
    } on FormatException {
      // not a zlib stream (e.g. font file) - skip
    }
    i = end;
  }
  return latin1.decode(out.takeBytes(), allowInvalid: true);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('fitBriefingImageSize keeps image inside landscape a4 page', () {
    final format = PdfPageFormat.a4.landscape;
    final contentW = format.width - format.marginLeft - format.marginRight;
    final availH = format.height -
        format.marginTop -
        format.marginBottom;
    for (final (w, h) in [(800, 600), (1600, 900), (4, 4), (2400, 1600)]) {
      final size = StagePdfExporter.fitBriefingImageSize(
        w.toDouble(),
        h.toDouble(),
        format,
      );
      expect(size.width, lessThanOrEqualTo(contentW + 0.1));
      expect(size.height, lessThanOrEqualTo(availH + 0.1));
      expect(size.width, greaterThan(0));
      expect(size.height, greaterThan(0));
    }
  });

  test('buildDocument embeds the snapshot as a PDF image XObject', () async {
    final font = await StagePdfExporter.loadTitleFont();
    final doc = StagePdfExporter.buildDocument(
      Stage(id: 's1', title: 'Новый стейдж', elements: []),
      makePng(800, 600),
      font,
    );
    final bytes = await doc.save();

    expect(bytes.length, greaterThan(50000),
        reason: 'a real snapshot must be embedded, not dropped by layout');
    final ascii = String.fromCharCodes(bytes);
    expect(ascii.contains('/Subtype/Image'), isTrue,
        reason: 'PDF must contain an image XObject');
    final content = inflateAllStreams(bytes);
    expect(content.contains(' Do'), isTrue,
        reason: 'content stream must draw the image via the Do operator');
  });

  test('buildDocument exports picture only: landscape page, no briefing text',
      () async {
    final font = await StagePdfExporter.loadTitleFont();
    final stage = Stage(
      id: 's1',
      title: 'Брифинг-стейдж',
      briefing: const StageBriefing(
        exerciseCode: 'C4',
        exerciseKind: 'Стандарт',
        minShots: '12',
        procedure: 'По сигналу двигаться справа налево',
      ),
      matchInfo: const MatchInfo(
        title: 'Финал Кубка России',
        dates: '11 — 16 Ноября 2026',
        city: 'г. Санкт-Петербург',
      ),
    );
    final doc = StagePdfExporter.buildDocument(stage, makePng(800, 600), font);
    final bytes = await doc.save();

    expect(asciiPageCount(bytes), 1,
        reason: 'PDF must be a single picture page');
    final content = inflateAllStreams(bytes);
    for (final text in <String>[
      'Вид упражнения',
      'Минимум выстрелов',
      'Зачетных попаданий',
      'Мишени',
      'Положение оружия',
      'Процедура',
      'Угол безопасности',
      'Ускоренный подсчет',
      'Финал Кубка России',
      'Брифинг-стейдж',
    ]) {
      expect(content.contains(text), isFalse,
          reason: 'picture-only PDF must not contain "$text"');
    }
  });
}

int asciiPageCount(List<int> bytes) {
  final ascii = String.fromCharCodes(bytes);
  if (ascii.contains('/Count 2')) {
    return 2;
  }
  return ascii.contains('/Count 1') ? 1 : 0;
}
