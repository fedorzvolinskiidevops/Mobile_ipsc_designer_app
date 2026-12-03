import 'package:flutter/services.dart';
import 'package:printing/printing.dart';

const _channel = MethodChannel('pdf_saver');

Future<void> chooseSaver(Uint8List bytes, String filename) async {
  try {
    await _channel.invokeMethod<String>(
      'savePdf',
      <String, dynamic>{'bytes': bytes, 'filename': filename},
    );
    return;
  } on PlatformException {
    // Downloads write failed (old Android, rare OEM restriction) -
    // fall back to the system share sheet so the user still gets the file.
    await Printing.sharePdf(bytes: bytes, filename: filename);
  }
}
