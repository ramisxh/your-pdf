import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:your_pdf/src/data/annotations.dart';

void main() {
  test('annotation store saves, reopens, edits and deletes page marks', () async {
    final root = await Directory.systemTemp.createTemp('yourpdf-marks');
    addTearDown(() => root.delete(recursive: true));
    final store = AnnotationStore(root: root);
    const source = '/private/source document.pdf';
    const first = PageMark(
      id: 'mark-1',
      kind: MarkKind.ink,
      color: 0xff241b4b,
      points: [MarkPoint(0.1, 0.2), MarkPoint(0.4, 0.7)],
    );

    await store.save(source, 2, const [first]);
    final reopened = await AnnotationStore(root: root).load(source, 2);
    expect(reopened.single.toJson(), first.toJson());
    expect(await store.load(source, 1), isEmpty);

    const edited = PageMark(
      id: 'mark-1',
      kind: MarkKind.text,
      color: 0xffa32b58,
      text: 'Approved',
      points: [MarkPoint(0.5, 0.5)],
    );
    await store.save(source, 2, const [edited]);
    expect((await store.load(source, 2)).single.text, 'Approved');
    await store.save(source, 2, const []);
    expect(await store.load(source, 2), isEmpty);
  });
}
