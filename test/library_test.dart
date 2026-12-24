import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:your_pdf/src/data/library.dart';
import 'package:your_pdf/src/engine/pdf_engine.dart';

void main() {
  test('safe filename handles separators and extension', () {
    expect(safePdfName(' report.PDF '), 'report.pdf');
    expect(safePdfName('..'), 'Document.pdf');
    expect(safePdfName('a/b'), 'a_b.pdf');
  });

  test('rotations wrap after four clockwise turns', () {
    const page = PageSpec('/tmp/document.pdf', 3);
    expect(page.rotate().turns, 1);
    expect(page.rotate().rotate().rotate().rotate().turns, 0);
    expect(page.toJson()['index'], 3);
  });

  test(
    'local library preserves copies and removes only selected copy',
    () async {
      final root = await Directory.systemTemp.createTemp('yourpdf-test');
      addTearDown(() => root.delete(recursive: true));
      final repo = LocalLibrary(root: root);
      Future<int> write(String path) async {
        await File(path).writeAsString('PDF test bytes');
        return 2;
      }

      final first = await repo.create('report.pdf', write);
      final second = await repo.create('report.pdf', write);
      expect(first.path, isNot(second.path));
      expect((await repo.load()).length, 2);
      await repo.remove(first);
      expect(await File(first.path).exists(), isFalse);
      expect(await File(second.path).exists(), isTrue);
      expect((await repo.load()).single.id, second.id);
    },
  );
  test(
    'failed creation removes temporary folder and leaves the index intact',
    () async {
      final root = await Directory.systemTemp.createTemp('yourpdf-test');
      addTearDown(() => root.delete(recursive: true));
      final repo = LocalLibrary(root: root);
      await expectLater(
        repo.create('test.pdf', (path) async {
          await File(path).writeAsString('partial');
          throw StateError('Bad PDF');
        }),
        throwsStateError,
      );
      expect(await repo.load(), isEmpty);
      expect(await root.list().toList(), isEmpty);
    },
  );
  test('settings persist independently from the PDF index', () async {
    final root = await Directory.systemTemp.createTemp('yourpdf-settings');
    addTearDown(() => root.delete(recursive: true));
    final library = LocalLibrary(root: root);
    expect(await library.readSetting('themeMode'), isNull);
    await library.writeSetting('themeMode', 'dark');
    expect(await library.readSetting('themeMode'), 'dark');
    expect(await library.load(), isEmpty);
  });
}
