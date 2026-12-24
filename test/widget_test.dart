import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:your_pdf/src/data/library.dart';
import 'package:your_pdf/src/engine/pdf_engine.dart';
import 'package:your_pdf/src/ui/app.dart';

class FakeEngine implements PdfEngine {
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
  Future<void> rasterize(
    String input,
    String output, {
    required int width,
    required int quality,
    bool a4 = false,
  }) async {}
}

void main() {
  testWidgets('workspace navigation and theme', (tester) async {
    final root = Directory.systemTemp.createTempSync('yourpdf-widget');
    addTearDown(() => root.deleteSync(recursive: true));
    await tester.pumpWidget(
      YourPdfApp(
        engine: FakeEngine(),
        library: LocalLibrary(root: root),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Open a PDF'), findsOneWidget);
    await tester.tap(find.text('Tools'));
    await tester.pumpAndSettle();
    expect(find.text('Images to PDF'), findsOneWidget);
    await tester.tap(find.text('Files'));
    await tester.pumpAndSettle();
    expect(find.text('Your files'), findsOneWidget);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Private by design'), findsOneWidget);
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.text('Private by design'))).brightness,
      Brightness.dark,
    );
    final savedTheme = await tester.runAsync(() async {
      for (var attempt = 0; attempt < 20; attempt++) {
        final value = await LocalLibrary(root: root).readSetting('themeMode');
        if (value != null) return value;
        await Future<void>.delayed(const Duration(milliseconds: 25));
      }
      return null;
    });
    expect(savedTheme, 'dark');
  });
}
