import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:your_pdf/src/data/thumbnail_cache.dart';

void main() {
  late Directory directory;
  late File source;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('thumbnail-cache');
    source = File('${directory.path}/source.pdf')..writeAsBytesSync([1, 2, 3]);
  });

  tearDown(() async {
    await directory.delete(recursive: true);
  });

  test('reuses cached bytes for the same page and render size', () async {
    final cache = ThumbnailCache(maxBytes: 10);
    var renders = 0;

    Future<Uint8List> render() async {
      renders++;
      return Uint8List.fromList([7, 8, 9]);
    }

    final first = await cache.get(
      path: source.path,
      page: 0,
      width: 300,
      render: render,
    );
    final second = await cache.get(
      path: source.path,
      page: 0,
      width: 300,
      render: render,
    );

    expect(identical(first, second), isTrue);
    expect(renders, 1);
    expect(cache.usedBytes, 3);
  });

  test('evicts the least recently used entry at the byte limit', () async {
    final cache = ThumbnailCache(maxBytes: 6);
    Future<Uint8List> bytes(int value) async =>
        Uint8List.fromList(List.filled(3, value));

    await cache.get(path: source.path, page: 0, width: 100, render: () => bytes(1));
    await cache.get(path: source.path, page: 1, width: 100, render: () => bytes(2));
    await cache.get(path: source.path, page: 0, width: 100, render: () => bytes(3));
    await cache.get(path: source.path, page: 2, width: 100, render: () => bytes(4));

    expect(cache.length, 2);
    expect(cache.usedBytes, 6);
    var renders = 0;
    await cache.get(
      path: source.path,
      page: 1,
      width: 100,
      render: () async {
        renders++;
        return Uint8List.fromList([9]);
      },
    );
    expect(renders, 1);
  });

  test('does not retain a single image larger than the cache budget', () async {
    final cache = ThumbnailCache(maxBytes: 2);
    var renders = 0;

    Future<Uint8List> render() async {
      renders++;
      return Uint8List.fromList([1, 2, 3]);
    }

    await cache.get(path: source.path, page: 0, width: 100, render: render);
    await cache.get(path: source.path, page: 0, width: 100, render: render);

    expect(renders, 2);
    expect(cache.usedBytes, 0);
  });

  test('invalidation frees cached bytes for the source', () async {
    final cache = ThumbnailCache(maxBytes: 4);
    await cache.get(
      path: source.path,
      page: 0,
      width: 100,
      render: () async => Uint8List.fromList([1, 2, 3]),
    );

    cache.invalidate(source.path);
    expect(cache.length, 0);
    expect(cache.usedBytes, 0);
  });
}
