import 'dart:io';
import 'package:image/image.dart' as img;

void main(List<String> args) {
  final bytes = File(args[0]).readAsBytesSync();
  final image = img.decodeJpg(bytes);
  if (image == null) {
    stderr.writeln('decode failed');
    exit(2);
  }
  stdout.writeln('${image.width}x${image.height}');
}
