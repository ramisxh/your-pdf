import 'package:flutter/services.dart';
import '../data/annotations.dart';

/// A source page and clockwise rotation relative to the original page.
class PageSpec {
  const PageSpec(this.path, this.index, {this.turns = 0, this.marks = const []});
  final String path;
  final int index;
  final int turns;
  final List<PageMark> marks;
  PageSpec rotate() => PageSpec(path, index, turns: (turns + 1) % 4, marks: marks);
  Map<String, Object> toJson() => {
        'path': path,
        'index': index,
        'turns': turns,
        'marks': marks.map((mark) => mark.toJson()).toList(),
      };
}

abstract interface class PdfEngine {
  Future<int> pageCount(String path);
  Future<Uint8List> render(String path, int index, {int width = 1000});
  Future<void> assemble(List<PageSpec> pages, String output);
  Future<void> imagesToPdf(List<String> images, String output);
  Future<void> rasterize(
    String input,
    String output, {
    required int width,
    required int quality,
    bool a4 = false,
  });
}

class NativePdfEngine implements PdfEngine {
  static const _channel = MethodChannel('app.yourpdf/engine');
  @override
  Future<int> pageCount(String path) async =>
      (await _channel.invokeMethod<int>('pageCount', {'path': path}))!;
  @override
  Future<Uint8List> render(String path, int index, {int width = 1000}) async =>
      (await _channel.invokeMethod<Uint8List>('render', {
        'path': path,
        'index': index,
        'width': width,
      }))!;
  @override
  Future<void> assemble(List<PageSpec> pages, String output) async {
    if (pages.isEmpty) throw ArgumentError('Choose at least one page.');
    final expectedMarks = pages.fold<int>(0, (count, page) => count + page.marks.length);
    final exportedMarks = await _channel.invokeMethod<int>('assemble', {
      'pages': pages.map((p) => p.toJson()).toList(),
      'output': output,
    });
    if (expectedMarks > 0 && exportedMarks != expectedMarks) {
      throw PlatformException(
        code: 'PDF_MARK_EXPORT',
        message: 'Expected ${expectedMarks} marks in the PDF, but the native engine exported ${exportedMarks ?? 0}.',
      );
    }
  }

  @override
  Future<void> imagesToPdf(List<String> images, String output) async {
    if (images.isEmpty) throw ArgumentError('Choose at least one image.');
    await _channel.invokeMethod<void>('imagesToPdf', {
      'images': images,
      'output': output,
    });
  }

  @override
  Future<void> rasterize(
    String input,
    String output, {
    required int width,
    required int quality,
    bool a4 = false,
  }) async {
    await _channel.invokeMethod<void>('rasterize', {
      'path': input,
      'output': output,
      'width': width,
      'quality': quality,
      'a4': a4,
    });
  }
}
