import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as im;
import 'package:mobile_ipsc_designer_app/core/models/stage.dart';
import 'package:mobile_ipsc_designer_app/core/models/stage_element.dart';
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

  test('fitBriefingImageSize keeps image inside a4 portrait content area', () {
    final format = PdfPageFormat.a4;
    final contentW = format.width - format.marginLeft - format.marginRight;
    final availH = format.height -
        format.marginTop -
        format.marginBottom -
        28.0 -
        10.0 -
        16.0 -
        10 * 24.0 -
        60.0;
    for (final (w, h) in [(800, 600), (1600, 900), (4, 4), (2400, 1600)]) {
      final size = StagePdfExporter.fitBriefingImageSize(
        w.toDouble(),
        h.toDouble(),
        format,
      );
      expect(size.width, lessThanOrEqualTo(contentW));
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
        reason: 'a real snapshot must be embedded, not dropped by Column layout');
    final ascii = String.fromCharCodes(bytes);
    expect(ascii.contains('/Subtype/Image'), isTrue,
        reason: 'PDF must contain an image XObject');
    final content = inflateAllStreams(bytes);
    expect(content.contains(' Do'), isTrue,
        reason: 'content stream must draw the image via the Do operator');
  });

  test('buildDocument uses a font with Cyrillic glyphs', () async {
    final font = await StagePdfExporter.loadTitleFont();
    final doc = StagePdfExporter.buildDocument(
      Stage(id: 's1', title: 'Новый стейдж', elements: []),
      makePng(4, 4),
      font,
    );
    final bytes = await doc.save();
    final ascii = String.fromCharCodes(bytes);
    expect(ascii.contains('Roboto-Bold'), isTrue,
        reason: 'title must use the bundled Roboto font, not Helvetica');
  });

  test('buildDocument creates single page: title, image, briefing', () async {
    final font = await StagePdfExporter.loadTitleFont();
    final stage = Stage(
      id: 's1',
      title: 'Брифинг-стейдж',
      briefing: const StageBriefing(
        exerciseKind: 'Стандарт',
        minShots: '12',
        procedure: 'По сигналу двигаться справа налево',
      ),
    );
    final doc = StagePdfExporter.buildDocument(stage, makePng(800, 600), font);
    final bytes = await doc.save();

    final labels = StagePdfExporter.briefingLabels;
    expect(labels, hasLength(10));
    expect(labels[4], 'Мишени');
    expect(labels[3], 'Зачетных попаданий');

    final ascii = String.fromCharCodes(bytes);
    expect(ascii.contains('/Count 1'), isTrue,
        reason: 'PDF must be a single page: title + image + briefing');
    expect(ascii.contains('/Count 2'), isFalse,
        reason: 'landscape gallery-only page must be gone');
  });

  test('briefingTitle composes atlim-style heading with code', () {
    final coded = Stage(
      id: 's1',
      title: '1',
      briefing: const StageBriefing(exerciseCode: 'C4'),
    );
    expect(StagePdfExporter.briefingTitle(coded), 'Упражнение 1 «C4»');
    final plain = Stage(id: 's2', title: 'Упражнение 2');
    expect(StagePdfExporter.briefingTitle(plain), 'Упражнение 2');
  });

  test('MAS block, rapid scoring and footer visibility flags', () {
    expect(const StageBriefing().hasMasBlock, isFalse);
    expect(const StageBriefing(masMinShots: '10').hasMasBlock, isTrue);
    expect(const StageBriefing(masMaxPointsMas: '45').hasMasBlock, isTrue);
    expect(const StageBriefing().rapidScoring, isFalse);
    expect(const StageBriefing(rapidScoring: true).rapidScoring, isTrue);
    expect(const MatchInfo().isEmpty, isTrue);
    expect(
      const MatchInfo(city: 'г. Санкт-Петербург').isEmpty,
      isFalse,
    );
  });

  test('buildDocument stays single page with MAS block and match footer',
      () async {
    final font = await StagePdfExporter.loadTitleFont();
    final stage = Stage(
      id: 's1',
      title: '1',
      briefing: const StageBriefing(
        exerciseCode: 'C4',
        masMinShots: '10',
        masMaxPoints: '50',
        masScoringHits: '5',
        masMaxPointsMas: '45',
        rapidScoring: true,
      ),
      matchInfo: const MatchInfo(
        title: 'Финал Кубка России',
        dates: '11 — 16 Ноября 2026',
        city: 'г. Санкт-Петербург',
      ),
    );
    final doc = StagePdfExporter.buildDocument(stage, makePng(800, 600), font);
    final bytes = await doc.save();

    expect(StagePdfExporter.briefingTitle(stage), 'Упражнение 1 «C4»');
    final ascii = String.fromCharCodes(bytes);
    expect(ascii.contains('/Count 1'), isTrue,
        reason: 'MAS block and footer must stay on the single briefing page');
    expect(ascii.contains('/Count 2'), isFalse);
  });

  test('effectiveTargets prefers manual briefing value', () {
    final stage = Stage(
      id: 's1',
      title: 's',
      elements: const [
        StageElement(
          id: 'a',
          type: StageElementType.ipscStandart,
          position: Offset(0, 40),
          width: 0.45,
          height: 0.8,
        ),
      ],
      briefing: const StageBriefing(targets: 'IPSC Standart 1, Мини-поппер 2'),
    );
    expect(StagePdfExporter.effectiveTargets(stage),
        'IPSC Standart 1, Мини-поппер 2');
  });

  test('effectiveTargets falls back to gallery summary', () {
    final stage = Stage(
      id: 's1',
      title: 's',
      elements: const [
        StageElement(
          id: 'a',
          type: StageElementType.ipscStandart,
          position: Offset(0, 40),
          width: 0.45,
          height: 0.8,
        ),
        StageElement(
          id: 'b',
          type: StageElementType.ipscStandart,
          position: Offset(1, 40),
          width: 0.45,
          height: 0.8,
        ),
        StageElement(
          id: 'p',
          type: StageElementType.miniPopper,
          position: Offset(-1, 42),
          width: 0.175,
          height: 0.4,
        ),
        StageElement(
          id: 'f',
          type: StageElementType.faultLine,
          position: Offset(0, 48),
          width: 3,
          height: 0.05,
        ),
      ],
    );
    expect(
      StagePdfExporter.effectiveTargets(stage),
      'IPSC Standart 2, Мини-поппер 1',
    );
  });

  test('effectiveScoringHits prefers manual value then counts gallery targets',
      () {
    final elements = <StageElement>[
      const StageElement(
        id: 'a',
        type: StageElementType.ipscStandart,
        position: Offset(0, 40),
        width: 0.45,
        height: 0.8,
      ),
      const StageElement(
        id: 'ns',
        type: StageElementType.nsIpsc,
        position: Offset(1, 40),
        width: 0.45,
        height: 0.8,
      ),
      const StageElement(
        id: 'p',
        type: StageElementType.miniPopper,
        position: Offset(-1, 42),
        width: 0.175,
        height: 0.4,
      ),
      const StageElement(
        id: 'pns',
        type: StageElementType.popperNs,
        position: Offset(-2, 42),
        width: 0.35,
        height: 0.8,
      ),
      const StageElement(
        id: 'f',
        type: StageElementType.faultLine,
        position: Offset(0, 48),
        width: 3,
        height: 0.05,
      ),
    ];
    final manual = Stage(
      id: 's1',
      title: 's',
      elements: elements,
      briefing: const StageBriefing(scoringHits: '7'),
    );
    expect(StagePdfExporter.effectiveScoringHits(manual), '7');

    final auto = Stage(id: 's2', title: 's', elements: elements);
    expect(StagePdfExporter.effectiveScoringHits(auto), '2');
  });
}
