import 'dart:io';
import 'package:image/image.dart' as img;

const String srcPath =
    '/mnt/c/Users/ThinkPro/AppData/Local/Temp/rufp/icon_source.bin';
const String androidRes =
    '/home/thinkpro/Mobile_ipsc_designer_app/android/app/src/main/res';
const String iosAssets =
    '/home/thinkpro/Mobile_ipsc_designer_app/ios/Runner/Assets.xcassets/AppIcon.appiconset';

const Map<String, int> androidLegacy = <String, int>{
  'mdpi': 48,
  'hdpi': 72,
  'xhdpi': 96,
  'xxhdpi': 144,
  'xxxhdpi': 192,
};

const Map<String, int> androidForeground = <String, int>{
  'mdpi': 108,
  'hdpi': 162,
  'xhdpi': 216,
  'xxhdpi': 324,
  'xxxhdpi': 432,
};

const Map<String, int> iosIcons = <String, int>{
  'Icon-App-20x20@1x.png': 20,
  'Icon-App-20x20@2x.png': 40,
  'Icon-App-20x20@3x.png': 60,
  'Icon-App-29x29@1x.png': 29,
  'Icon-App-29x29@2x.png': 58,
  'Icon-App-29x29@3x.png': 87,
  'Icon-App-40x40@1x.png': 40,
  'Icon-App-40x40@2x.png': 80,
  'Icon-App-40x40@3x.png': 120,
  'Icon-App-60x60@2x.png': 120,
  'Icon-App-60x60@3x.png': 180,
  'Icon-App-76x76@1x.png': 76,
  'Icon-App-76x76@2x.png': 152,
  'Icon-App-83.5x83.5@2x.png': 167,
  'Icon-App-1024x1024@1x.png': 1024,
};

String toHex(img.Pixel p) {
  String h(int v) => v.toRadixString(16).padLeft(2, '0');
  return '#${h(p.r.toInt())}${h(p.g.toInt())}${h(p.b.toInt())}';
}

bool isBlue(img.Pixel p) => p.b > 120 && p.b > p.r + 30;

bool isLight(img.Pixel p) => p.r > 180 && p.g > 180 && p.b > 180;

void main() {
  final src = img.decodeJpg(File(srcPath).readAsBytesSync());
  if (src == null) {
    stderr.writeln('decode failed');
    exit(2);
  }

  int minX = src.width, minY = src.height, maxX = -1, maxY = -1;
  for (var y = 0; y < src.height; y++) {
    for (var x = 0; x < src.width; x++) {
      if (isBlue(src.getPixel(x, y))) {
        if (x < minX) minX = x;
        if (x > maxX) maxX = x;
        if (y < minY) minY = y;
        if (y > maxY) maxY = y;
      }
    }
  }
  if (maxX < 0) {
    stderr.writeln('no blue pixels found');
    exit(2);
  }
  final icon = img.copyCrop(
    src,
    x: minX,
    y: minY,
    width: maxX - minX + 1,
    height: maxY - minY + 1,
  );
  stdout.writeln('cropped ${icon.width}x${icon.height}');

  final radius = (icon.width * 0.09).toInt();
  for (var y = 0; y < icon.height; y++) {
    for (var x = 0; x < icon.width; x++) {
      final inCorner = (x < radius || x >= icon.width - radius) &&
          (y < radius || y >= icon.height - radius);
      if (!inCorner) continue;
      final p = icon.getPixel(x, y);
      if (!isLight(p)) continue;
      final sampleX = x < radius ? radius + 4 : icon.width - radius - 5;
      final sampleY = y < radius ? radius + 4 : icon.height - radius - 5;
      final fill = icon.getPixel(sampleX, sampleY);
      icon.setPixelRgba(x, y, fill.r, fill.g, fill.b, 255);
    }
  }

  final bgPixel = icon.getPixel(icon.width ~/ 2, 3);
  final bgHex = toHex(bgPixel);
  stdout.writeln('background $bgHex');

  img.Image resize(int side) => img.copyResize(
        icon,
        width: side,
        height: side,
        interpolation: img.Interpolation.average,
      );

  androidLegacy.forEach((density, side) {
    final dir = Directory('$androidRes/mipmap-$density');
    dir.createSync(recursive: true);
    File('${dir.path}/ic_launcher.png')
        .writeAsBytesSync(img.encodePng(resize(side)));
  });

  androidForeground.forEach((density, side) {
    final dir = Directory('$androidRes/mipmap-$density');
    dir.createSync(recursive: true);
    final canvas = img.Image(width: side, height: side);
    final contentSide = (side * 0.86).toInt();
    final content = img.copyResize(
      icon,
      width: contentSide,
      height: contentSide,
      interpolation: img.Interpolation.average,
    );
    final offset = (side - contentSide) ~/ 2;
    img.compositeImage(canvas, content, dstX: offset, dstY: offset);
    File('${dir.path}/ic_launcher_foreground.png')
        .writeAsBytesSync(img.encodePng(canvas));
  });

  final anydpi = Directory('$androidRes/mipmap-anydpi-v26');
  anydpi.createSync(recursive: true);
  File('${anydpi.path}/ic_launcher.xml').writeAsStringSync('''
<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_launcher_background"/>
    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>
</adaptive-icon>
''');
  final valuesDir = Directory('$androidRes/values');
  valuesDir.createSync(recursive: true);
  File('${valuesDir.path}/colors.xml').writeAsStringSync('''
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="ic_launcher_background">$bgHex</color>
</resources>
''');

  iosIcons.forEach((name, side) {
    File('$iosAssets/$name').writeAsBytesSync(img.encodePng(resize(side)));
  });

  stdout.writeln('done');
}
