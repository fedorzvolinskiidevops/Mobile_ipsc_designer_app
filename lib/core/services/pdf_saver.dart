import 'dart:typed_data';

import 'stage_pdf_exporter_io.dart'
    if (dart.library.html) 'stage_pdf_exporter_web.dart';

Future<bool> pdfSaver(List<int> bytes, String filename) =>
    chooseSaver(Uint8List.fromList(bytes), filename);
