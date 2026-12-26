import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:your_pdf/src/data/annotations.dart';
import 'package:your_pdf/src/engine/pdf_engine.dart';
import 'package:your_pdf/src/engine/ocr_service.dart';

Future<String> makeImage(Directory dir, String name, ui.Color color) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  canvas.drawColor(color, ui.BlendMode.src);
  final picture = recorder.endRecording();
  final image = await picture.toImage(160, 100);
  final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!;
  final file = File('${dir.path}/$name.png');
  await file.writeAsBytes(bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes));
  image.dispose();
  picture.dispose();
  return file.path;
}

Future<String> makeTextImage(Directory dir) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder)
    ..drawColor(const ui.Color(0xffffffff), ui.BlendMode.src);
  final builder = ui.ParagraphBuilder(
    ui.ParagraphStyle(textDirection: ui.TextDirection.ltr),
  )
    ..pushStyle(const ui.TextStyle(
      color: ui.Color(0xff000000),
      fontSize: 52,
      fontWeight: ui.FontWeight.bold,
    ))
    ..addText('YOUR PDF TEST 12345')
    ..pop();
  final paragraph = builder.build()
    ..layout(const ui.ParagraphConstraints(width: 1000));
  canvas.drawParagraph(paragraph, const ui.Offset(20, 24));
  final picture = recorder.endRecording();
  final image = await picture.toImage(1100, 130);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  final file = File('${dir.path}/ocr-test.png');
  await file.writeAsBytes(
    data!.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
  );
  image.dispose();
  picture.dispose();
  return file.path;
}

Future<int> countRedInk(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  final image = (await codec.getNextFrame()).image;
  final rgba = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  var count = 0;
  for (var offset = 0; offset < rgba.lengthInBytes; offset += 4) {
    final red = rgba.getUint8(offset);
    final blue = rgba.getUint8(offset + 2);
    if (red > 120 && red > blue + 25) count++;
  }
  image.dispose();
  codec.dispose();
  return count;
}

Future<(int, int, int, int)> inspect(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  final image = (await codec.getNextFrame()).image;
  final rgba = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  final offset = ((image.height ~/ 2) * image.width + image.width ~/ 2) * 4;
  final result = (image.width, image.height, rgba.getUint8(offset), rgba.getUint8(offset + 2));
  image.dispose();
  codec.dispose();
  return result;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final engine = NativePdfEngine();
  testWidgets('native PDF round trip: image conversion, render, merge, reorder, duplicate, rotate, extract, rasterize and A4', (tester) async {
    await tester.runAsync(() async {
    debugPrint('native-test: async lane started');
    final dir = await Directory.systemTemp.createTemp('yourpdf-native');
    addTearDown(() => dir.delete(recursive: true));
    debugPrint('native-test: temp directory ready');
    final textImage = await makeTextImage(dir);
    debugPrint('native-test: starting on-device OCR');
    final recognized = await const OnDeviceOcr().recognizeImage(textImage);
    debugPrint('native-test: OCR recognized "$recognized"');
    expect(recognized.toUpperCase(), contains('YOUR PDF'));
    String path(String name) => '${dir.path}/$name.pdf';
    final red = await makeImage(dir, 'red', const ui.Color(0xffff0000));
    final blue = await makeImage(dir, 'blue', const ui.Color(0xff0000ff));
    final a = path('a');
    final b = path('b');
    await engine.imagesToPdf([red, blue], a);
    debugPrint('native-test: first PDF created');
    await engine.imagesToPdf([blue], b);
    expect(await engine.pageCount(a), 2);
    expect(await engine.pageCount(b), 1);
    debugPrint('native-test: page counts verified');
    final first = await inspect(await engine.render(a, 0, width: 300));
    debugPrint('native-test: first page rendered');
    expect(first.$3, greaterThan(180));
    expect(first.$4, lessThan(80));
    expect(first.$2, greaterThan(first.$1));

    final merged = path('merged');
    debugPrint('native-test: starting page assembly');
    await engine.assemble([PageSpec(b, 0), PageSpec(a, 0).rotate(), PageSpec(a, 0)], merged);
    debugPrint('native-test: page assembly complete');
    expect(await engine.pageCount(merged), 3);
    final reordered = await inspect(await engine.render(merged, 0, width: 300));
    expect(reordered.$4, greaterThan(180));
    expect(reordered.$3, lessThan(80));
    final rotated = await inspect(await engine.render(merged, 1, width: 300));
    expect(rotated.$1, greaterThan(rotated.$2));
    expect(rotated.$3, greaterThan(180));
    final duplicate = await inspect(await engine.render(merged, 2, width: 300));
    expect(duplicate.$3, greaterThan(180));
    expect(duplicate.$2, greaterThan(duplicate.$1));

    final extracted = path('extracted');
    await engine.assemble([PageSpec(merged, 1)], extracted);
    expect(await engine.pageCount(extracted), 1);

    final signed = path('signed');
    debugPrint('native-test: starting annotation export');
    await engine.assemble([
      PageSpec(
        b,
        0,
        marks: const [
          PageMark(
            id: 'integration-signature',
            kind: MarkKind.signature,
            color: 0xffe11a1a,
            points: [MarkPoint(.42, .5), MarkPoint(.58, .5)],
          ),
        ],
      ),
    ], signed);
    expect(await engine.pageCount(signed), 1);
    final signedBytes = await engine.render(signed, 0, width: 300);
    final redPixels = await countRedInk(signedBytes);
    debugPrint('native-test: exported signature red pixels $redPixels');
    expect(redPixels, greaterThan(0));
    debugPrint('native-test: annotation export verified');
    final compressed = path('compressed');
    debugPrint('native-test: starting compression');
    await engine.rasterize(merged, compressed, width: 250, quality: 45);
    debugPrint('native-test: compression complete');
    expect(await engine.pageCount(compressed), 3);
    expect(await File(compressed).length(), greaterThan(0));
    final compressedPage = await inspect(await engine.render(compressed, 0, width: 200));
    expect(compressedPage.$4, greaterThan(150));
    final resized = path('a4');
    await engine.rasterize(extracted, resized, width: 300, quality: 80, a4: true);
    final a4 = await inspect(await engine.render(resized, 0, width: 300));
    expect(a4.$1 / a4.$2, closeTo(595.28 / 841.89, 0.025));
    expect(await engine.pageCount(resized), 1);
    await expectLater(engine.pageCount(path('missing')), throwsA(isA<PlatformException>()));
    await expectLater(engine.assemble([], path('empty')), throwsArgumentError);
    });
  });
}
