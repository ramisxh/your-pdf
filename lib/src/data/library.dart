import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'annotations.dart';

class LocalDocument {
  const LocalDocument({
    required this.id,
    required this.name,
    required this.path,
    required this.pages,
    required this.bytes,
    required this.created,
  });
  final String id, name, path;
  final int pages, bytes;
  final DateTime created;
  factory LocalDocument.fromJson(Map<String, dynamic> j, String root) =>
      LocalDocument(
        id: j['id'] as String,
        name: j['name'] as String,
        path: '$root/${j['id']}/${j['name']}',
        pages: j['pages'] as int,
        bytes: j['bytes'] as int,
        created: DateTime.parse(j['created'] as String),
      );
  Map<String, Object> toJson() => {
        'id': id,
        'name': name,
        'pages': pages,
        'bytes': bytes,
        'created': created.toIso8601String(),
      };
}

String safePdfName(String name) {
  var clean = name.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), '_').trim();
  if (clean.toLowerCase().endsWith('.pdf')) {
    clean = clean.substring(0, clean.length - 4);
  }
  clean = clean.replaceAll(RegExp(r'^\.+|[. ]+$'), '');
  if (clean.isEmpty) clean = 'Document';
  if (clean.length > 100) clean = clean.substring(0, 100);
  return '$clean.pdf';
}

String formatBytes(int bytes) => bytes >= 1024 * 1024
    ? '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB'
    : bytes >= 1024
        ? '${(bytes / 1024).toStringAsFixed(0)} KB'
        : '$bytes B';

class LocalLibrary {
  LocalLibrary({Directory? root}) : _providedRoot = root;
  final Directory? _providedRoot;
  Directory? _root;
  int _sequence = 0;
  Future<List<PageMark>> loadMarks(String path, int page) async =>
      AnnotationStore(root: await directory).load(path, page);

  Future<void> saveMarks(String path, int page, List<PageMark> marks) async =>
      AnnotationStore(root: await directory).save(path, page, marks);

  Future<Directory> get directory async {
    if (_root != null) return _root!;
    _root = _providedRoot ??
        Directory(
          '${(await getApplicationDocumentsDirectory()).path}/your_pdf',
        );
    await _root!.create(recursive: true);
    return _root!;
  }

  Future<List<LocalDocument>> load() async {
    final root = await directory;
    final index = File('${root.path}/index.json');
    if (!await index.exists()) return [];
    final list = jsonDecode(await index.readAsString()) as List<dynamic>;
    final result = <LocalDocument>[];
    for (final entry in list) {
      final doc = LocalDocument.fromJson(
        entry as Map<String, dynamic>,
        root.path,
      );
      if (await File(doc.path).exists()) result.add(doc);
    }
    return result..sort((a, b) => b.created.compareTo(a.created));
  }

  Future<void> _write(List<LocalDocument> documents) async {
    final root = await directory;
    final temporary = File('${root.path}/index.tmp');
    await temporary.writeAsString(
      jsonEncode(documents.map((d) => d.toJson()).toList()),
      flush: true,
    );
    await temporary.rename('${root.path}/index.json');
  }

  Future<String?> readSetting(String key) async {
    final root = await directory;
    final file = File('${root.path}/settings.json');
    if (!await file.exists()) return null;
    final settings = jsonDecode(await file.readAsString());
    if (settings is! Map<String, dynamic>) return null;
    return settings[key] as String?;
  }

  Future<void> writeSetting(String key, String value) async {
    final root = await directory;
    final file = File('${root.path}/settings.json');
    final settings = await file.exists()
        ? jsonDecode(await file.readAsString()) as Map<String, dynamic>
        : <String, dynamic>{};
    settings[key] = value;
    final temporary = File('${root.path}/settings.tmp');
    await temporary.writeAsString(jsonEncode(settings), flush: true);
    await temporary.rename(file.path);
  }

  Future<LocalDocument> create(
    String name,
    Future<int> Function(String path) write,
  ) async {
    final root = await directory;
    final id = '${DateTime.now().microsecondsSinceEpoch}-${_sequence++}';
    final folder = Directory('${root.path}/$id');
    await folder.create();
    final filename = safePdfName(name);
    final path = '${folder.path}/$filename';
    try {
      final pages = await write(path);
      if (pages < 1 || !await File(path).exists()) {
        throw StateError('No valid pages were created.');
      }
      final doc = LocalDocument(
        id: id,
        name: filename,
        path: path,
        pages: pages,
        bytes: await File(path).length(),
        created: DateTime.now(),
      );
      await _write([doc, ...await load()]);
      return doc;
    } catch (_) {
      await folder.delete(recursive: true);
      rethrow;
    }
  }

  Future<void> remove(LocalDocument doc) async {
    final documents = await load();
    await _write(documents.where((d) => d.id != doc.id).toList());
    final root = await directory;
    final folder = Directory('${root.path}/${doc.id}');
    if (await folder.exists()) await folder.delete(recursive: true);
  }
}
