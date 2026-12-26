import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:your_pdf/src/data/compression.dart';
import 'package:your_pdf/src/engine/pdf_engine.dart';

class _SizeEngine implements PdfEngine {
  final widths = <int>[];

  @override
  Future<int> pageCount(String path) async => 1;
  @override
  Future<Uint8List> render(String path, int index, {int width = 1000}) async =>
      Uint8List(0);
  @override
  Future<void> assemble(List<PageSpec> pages, String output) async {}
  @override
  Future<void> imagesToPdf(List<String> images, String output) async {}
  @override
  Future<void> rasterize(String input, String output,
      {required int width, required int quality, bool a4 = false}) async {
    widths.add(width);
    final size = (width * quality / 10).round();
    await File(output).writeAsBytes(List<int>.filled(size, 7));
  }
}

void main() {
  test('stops when the requested size is met and preserves the source', () async {
    final dir = await Directory.systemTemp.createTemp('yourpdf-compress');
    addTearDown(() => dir.delete(recursive: true));
    final input = File('${dir.path}/input.pdf');
    await input.writeAsString('original');
    final output = '${dir.path}/output.pdf';
    final engine = _SizeEngine();

    final result = await compressToTarget(
      engine: engine,
      input: input.path,
      output: output,
      targetBytes: 9_000,
    );

    expect(result.targetMet, isTrue);
    expect(result.actualBytes, 8_500);
    expect(engine.widths, [1800, 1500, 1250]);
    expect(await input.readAsString(), 'original');
    expect(await File(output).length(), result.actualBytes);
    expect((await dir.list().toList()).length, 2);
  });

  test('returns the smallest successful copy when target is unattainable', () async {
    final dir = await Directory.systemTemp.createTemp('yourpdf-compress');
    addTearDown(() => dir.delete(recursive: true));
    final input = File('${dir.path}/input.pdf');
    await input.writeAsString('original');
    final engine = _SizeEngine();

    final result = await compressToTarget(
      engine: engine,
      input: input.path,
      output: '${dir.path}/output.pdf',
      targetBytes: 1,
    );

    expect(result.targetMet, isFalse);
    expect(result.actualBytes, 1056);
    expect(engine.widths, hasLength(7));
    expect(await input.readAsString(), 'original');
  });

  test('rejects a nonpositive target without creating a candidate', () async {
    final dir = await Directory.systemTemp.createTemp('yourpdf-compress');
    addTearDown(() => dir.delete(recursive: true));
    final input = File('${dir.path}/input.pdf');
    await input.writeAsString('original');
    final engine = _SizeEngine();

    await expectLater(
      compressToTarget(
        engine: engine,
        input: input.path,
        output: '${dir.path}/output.pdf',
        targetBytes: 0,
      ),
      throwsArgumentError,
    );
    expect(engine.widths, isEmpty);
    expect(await input.readAsString(), 'original');
  });
}
