import 'dart:io';

import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:printing/printing.dart';

const _channel = MethodChannel('pdf_saver');

const _desktopPlatforms = {TargetPlatform.windows, TargetPlatform.macOS};

Future<void> chooseSaver(Uint8List bytes, String filename) async {
  if (_desktopPlatforms.contains(defaultTargetPlatform)) {
    await _saveWithFileDialog(bytes, filename);
    return;
  }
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

Future<void> _saveWithFileDialog(Uint8List bytes, String filename) async {
  final location = await FileSelectorPlatform.instance.getSaveLocation(
    acceptedTypeGroups: const <XTypeGroup>[
      XTypeGroup(label: 'PDF', extensions: <String>['pdf']),
    ],
    options: SaveDialogOptions(suggestedName: filename),
  );
  if (location == null) {
    throw const _FileSelectionCancelled();
  }
  final file = File(location.path);
  await file.writeAsBytes(bytes);
}

class _FileSelectionCancelled implements Exception {
  const _FileSelectionCancelled();

  @override
  String toString() => 'Сохранение отменено';
}
