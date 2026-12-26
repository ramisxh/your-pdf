import 'dart:convert';
import 'dart:io';

class MarkPoint {
  const MarkPoint(this.x, this.y);
  final double x;
  final double y;

  Map<String, Object> toJson() => {'x': x, 'y': y};
  factory MarkPoint.fromJson(Map<String, dynamic> json) =>
      MarkPoint((json['x'] as num).toDouble(), (json['y'] as num).toDouble());
}

enum MarkKind { text, ink, signature }

class PageMark {
  const PageMark({
    required this.id,
    required this.kind,
    required this.color,
    this.text = '',
    this.points = const [],
  });

  final String id;
  final MarkKind kind;
  final int color;
  final String text;
  final List<MarkPoint> points;

  Map<String, Object> toJson() => {
        'id': id,
        'kind': kind.name,
        'color': color,
        'text': text,
        'points': points.map((point) => point.toJson()).toList(),
      };

  factory PageMark.fromJson(Map<String, dynamic> json) => PageMark(
        id: json['id'] as String,
        kind: MarkKind.values.byName(json['kind'] as String),
        color: json['color'] as int,
        text: json['text'] as String? ?? '',
        points: (json['points'] as List<dynamic>? ?? const [])
            .map((item) => MarkPoint.fromJson(item as Map<String, dynamic>))
            .toList(),
      );
}

/// Stores private annotation sidecars outside the source PDF's directory.
class AnnotationStore {
  AnnotationStore({required Directory root}) : _root = root;
  final Directory _root;

  File _file(String path) {
    final key = base64Url.encode(utf8.encode(path)).replaceAll('=', '');
    return File('${_root.path}/annotations/$key.json');
  }

  Future<List<PageMark>> load(String path, int page) async {
    final file = _file(path);
    if (!await file.exists()) return const [];
    final decoded = jsonDecode(await file.readAsString());
    if (decoded is! Map<String, dynamic>) return const [];
    final marks = decoded['$page'];
    if (marks is! List<dynamic>) return const [];
    return marks
        .map((mark) => PageMark.fromJson(mark as Map<String, dynamic>))
        .toList();
  }

  Future<void> save(String path, int page, List<PageMark> marks) async {
    final file = _file(path);
    await file.parent.create(recursive: true);
    final data = await file.exists()
        ? jsonDecode(await file.readAsString()) as Map<String, dynamic>
        : <String, dynamic>{};
    if (marks.isEmpty) {
      data.remove('$page');
    } else {
      data['$page'] = marks.map((mark) => mark.toJson()).toList();
    }
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsString(jsonEncode(data), flush: true);
    await temporary.rename(file.path);
  }
}
