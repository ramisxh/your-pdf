import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../data/annotations.dart';
import '../data/thumbnail_cache.dart';
import '../engine/pdf_engine.dart';

typedef SavePages = Future<void> Function(List<PageSpec> pages, String name);
typedef LoadMarks = Future<List<PageMark>> Function(PageSpec page);
typedef SaveMarks = Future<void> Function(PageSpec page, List<PageMark> marks);

class PagePreview extends StatefulWidget {
  const PagePreview({
    super.key,
    required this.engine,
    required this.page,
    this.width = 1000,
  });
  final PdfEngine engine;
  final PageSpec page;
  final int width;
  @override
  State<PagePreview> createState() => _PagePreviewState();
}

class _PagePreviewState extends State<PagePreview> {
  late Future<Uint8List> _image;
  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant PagePreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.page.path != widget.page.path ||
        oldWidget.page.index != widget.page.index ||
        oldWidget.width != widget.width) {
      _load();
    }
  }

  void _load() => _image = thumbnailCache.get(
        path: widget.page.path,
        page: widget.page.index,
        width: widget.width,
        render: () => widget.engine.render(
          widget.page.path,
          widget.page.index,
          width: widget.width,
        ),
      );
  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List>(
        future: _image,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(child: Icon(Icons.broken_image_outlined));
          }
          if (!snapshot.hasData) {
            return const Center(
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            );
          }
          return RotatedBox(
            quarterTurns: widget.page.turns,
            child: Image.memory(
              snapshot.data!,
              fit: BoxFit.contain,
              gaplessPlayback: true,
            ),
          );
        },
      );
}

class _EditorPage {
  _EditorPage(this.id, this.spec);
  final int id;
  PageSpec spec;
}

enum _MarkMode { none, ink, signature }

class _MarkPainter extends CustomPainter {
  const _MarkPainter({
    required this.marks,
    required this.draft,
    required this.draftColor,
  });
  final List<PageMark> marks;
  final List<MarkPoint>? draft;
  final Color draftColor;

  @override
  void paint(Canvas canvas, Size size) {
    for (final mark in marks) {
      final color = Color(mark.color);
      if (mark.kind == MarkKind.text && mark.points.isNotEmpty) {
        final point = mark.points.first;
        final painter = TextPainter(
          text: TextSpan(
            text: mark.text,
            style: TextStyle(
              color: color,
              fontSize: 17,
              fontWeight: FontWeight.w600,
              backgroundColor: Colors.white.withValues(alpha: .75),
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: size.width * .8);
        painter.paint(canvas, Offset(point.x * size.width, point.y * size.height));
      } else {
        _drawPath(canvas, size, mark.points, color);
      }
    }
    if (draft != null) _drawPath(canvas, size, draft!, draftColor);
  }

  void _drawPath(Canvas canvas, Size size, List<MarkPoint> points, Color color) {
    if (points.isEmpty) return;
    final paint = Paint()
      ..color = color
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    if (points.length == 1) {
      canvas.drawCircle(
        Offset(points.single.x * size.width, points.single.y * size.height),
        1.6,
        paint,
      );
      return;
    }
    final path = Path()
      ..moveTo(points.first.x * size.width, points.first.y * size.height);
    for (final point in points.skip(1)) {
      path.lineTo(point.x * size.width, point.y * size.height);
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _MarkPainter oldDelegate) =>
      oldDelegate.marks != marks ||
      oldDelegate.draft != draft ||
      oldDelegate.draftColor != draftColor;
}

class PdfEditor extends StatefulWidget {
  const PdfEditor({
    super.key,
    required this.engine,
    required this.initial,
    required this.title,
    required this.onSave,
    required this.loadMarks,
    required this.saveMarks,
    this.organize = false,
    this.saveLabel = 'Save a copy',
  });
  final PdfEngine engine;
  final List<PageSpec> initial;
  final String title;
  final SavePages onSave;
  final LoadMarks loadMarks;
  final SaveMarks saveMarks;
  final bool organize;
  final String saveLabel;
  @override
  State<PdfEditor> createState() => _PdfEditorState();
}

class _PdfEditorState extends State<PdfEditor> {
  late List<_EditorPage> _pages;
  late int _next;
  late bool _organize;
  int _current = 0;
  bool _busy = false;
  bool _changed = false;
  final Map<String, List<PageMark>> _marks = {};
  _MarkMode _markMode = _MarkMode.none;
  List<MarkPoint>? _draftPoints;

  String _markKey(PageSpec spec) => '${spec.path}#${spec.index}';
  List<PageMark> get _visibleMarks =>
      _marks[_markKey(_pages[_current].spec)] ?? const [];

  @override
  void initState() {
    super.initState();
    _pages = [
      for (var i = 0; i < widget.initial.length; i++)
        _EditorPage(i, widget.initial[i]),
    ];
    _next = _pages.length;
    _organize = widget.organize;
    _loadCurrentMarks();
  }

  Future<void> _loadCurrentMarks() async {
    final spec = _pages[_current].spec;
    final key = _markKey(spec);
    if (_marks.containsKey(key)) return;
    try {
      final marks = await widget.loadMarks(spec);
      if (mounted && key == _markKey(_pages[_current].spec)) {
        setState(() => _marks[key] = marks);
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not load page marks: $error')),
        );
      }
    }
  }

  Future<void> _storeMarks(String key, PageSpec spec, List<PageMark> marks) async {
    setState(() => _marks[key] = marks);
    try {
      await widget.saveMarks(spec, marks);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save page marks: $error')),
        );
      }
    }
  }

  Future<void> _addTextMark({PageMark? existing}) async {
    final controller = TextEditingController(text: existing?.text ?? '');
    final text = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(existing == null ? 'Add text' : 'Edit text'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: 3,
          decoration: const InputDecoration(labelText: 'Text'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (text == null || text.isEmpty || !mounted) return;
    final spec = _pages[_current].spec;
    final key = _markKey(spec);
    final marks = List<PageMark>.from(_marks[key] ?? const []);
    if (existing != null) marks.removeWhere((mark) => mark.id == existing.id);
    marks.add(PageMark(
      id: existing?.id ?? DateTime.now().microsecondsSinceEpoch.toString(),
      kind: MarkKind.text,
      text: text,
      color: Theme.of(context).colorScheme.primary.toARGB32(),
      points: existing?.points ?? const [MarkPoint(.5, .5)],
    ));
    await _storeMarks(key, spec, marks);
  }

  void _startMark(_MarkMode mode) {
    setState(() {
      _markMode = mode;
      _draftPoints = null;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(mode == _MarkMode.signature
          ? 'Draw your signature on the page.'
          : 'Draw on the page. Tap the pen again to finish.')),
    );
  }

  MarkPoint _normalized(Offset point, Size size) => MarkPoint(
        (point.dx / size.width).clamp(0.0, 1.0),
        (point.dy / size.height).clamp(0.0, 1.0),
      );

  void _beginStroke(DragStartDetails details, Size size) {
    if (_markMode == _MarkMode.none) return;
    setState(() => _draftPoints = [_normalized(details.localPosition, size)]);
  }

  void _extendStroke(DragUpdateDetails details, Size size) {
    if (_draftPoints == null) return;
    setState(() => _draftPoints = [...?_draftPoints, _normalized(details.localPosition, size)]);
  }

  Future<void> _finishStroke() async {
    final points = _draftPoints;
    if (points == null || points.isEmpty) return;
    final spec = _pages[_current].spec;
    final key = _markKey(spec);
    final marks = List<PageMark>.from(_marks[key] ?? const [])
      ..add(PageMark(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        kind: _markMode == _MarkMode.signature ? MarkKind.signature : MarkKind.ink,
        color: Theme.of(context).colorScheme.primary.toARGB32(),
        points: points,
      ));
    setState(() {
      _draftPoints = null;
      _markMode = _MarkMode.none;
    });
    await _storeMarks(key, spec, marks);
  }

  Future<void> _deleteLastMark() async {
    if (_visibleMarks.isEmpty) return;
    final spec = _pages[_current].spec;
    final key = _markKey(spec);
    final marks = List<PageMark>.from(_visibleMarks)..removeLast();
    await _storeMarks(key, spec, marks);
  }

  void _remove(int i) {
    if (_pages.length == 1) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Keep at least one page.')));
      return;
    }
    setState(() {
      _pages.removeAt(i);
      if (_current >= _pages.length) _current = _pages.length - 1;
      _changed = true;
    });
  }

  Future<void> _save() async {
    final suggested = widget.title.replaceFirst(
      RegExp(r'\.pdf$', caseSensitive: false),
      '',
    );
    final controller = TextEditingController(text: '$suggested - edited.pdf');
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Name your PDF'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Filename'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (name == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final pagesWithMarks = <PageSpec>[];
      for (final page in _pages) {
        final key = _markKey(page.spec);
        final marks = _marks[key] ?? await widget.loadMarks(page.spec);
        pagesWithMarks.add(PageSpec(
          page.spec.path,
          page.spec.index,
          turns: page.spec.turns,
          marks: marks,
        ));
      }
      await widget.onSave(pagesWithMarks, name);
      if (mounted) {
        _changed = false;
        Navigator.pop(context);
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Could not save: $error')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _back() async {
    if (!_changed) {
      Navigator.pop(context);
      return;
    }
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Discard changes?'),
        content: const Text('Your original PDF is unchanged.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep editing'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    if (discard == true && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return PopScope(
      canPop: !_changed && !_busy,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_busy) _back();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: _busy ? null : _back,
          ),
          title: Text(widget.title, overflow: TextOverflow.ellipsis),
          actions: [
            PopupMenuButton<String>(
              tooltip: 'Annotate or sign',
              enabled: !_busy,
              icon: const Icon(Icons.draw_outlined),
              onSelected: (action) {
                if (action == 'text') _addTextMark();
                if (action == 'draw') {
                  if (_markMode == _MarkMode.ink) {
                    _finishStroke();
                  } else {
                    _startMark(_MarkMode.ink);
                  }
                }
                if (action == 'signature') {
                  if (_markMode == _MarkMode.signature) {
                    _finishStroke();
                  } else {
                    _startMark(_MarkMode.signature);
                  }
                }
                if (action == 'edit' && _visibleMarks.isNotEmpty) {
                  final last = _visibleMarks.last;
                  if (last.kind == MarkKind.text) _addTextMark(existing: last);
                }
                if (action == 'delete') _deleteLastMark();
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'text', child: Text('Add text note')),
                PopupMenuItem(value: 'draw', child: Text('Draw annotation')),
                PopupMenuItem(value: 'signature', child: Text('Draw signature')),
                PopupMenuDivider(),
                PopupMenuItem(value: 'edit', child: Text('Edit last text note')),
                PopupMenuItem(value: 'delete', child: Text('Delete last mark')),
              ],
            ),
            IconButton(
              tooltip: 'Save a new PDF',
              onPressed: _busy ? null : _save,
              icon: const Icon(Icons.file_download_outlined),
            ),
          ],
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
              child: Row(
                children: [
                  Expanded(
                    child: SegmentedButton<bool>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(
                          value: false,
                          icon: Icon(Icons.menu_book_outlined),
                          label: Text('Read'),
                        ),
                        ButtonSegment(
                          value: true,
                          icon: Icon(Icons.view_agenda_outlined),
                          label: Text('Pages'),
                        ),
                      ],
                      selected: {_organize},
                      onSelectionChanged: _busy
                          ? null
                          : (set) => setState(() => _organize = set.first),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _organize
                  ? ReorderableListView.builder(
                      padding: const EdgeInsets.fromLTRB(18, 2, 18, 16),
                      buildDefaultDragHandles: false,
                      itemCount: _pages.length,
                      onReorder: (from, to) {
                        if (_busy) return;
                        setState(() {
                          if (to > from) to--;
                          _pages.insert(to, _pages.removeAt(from));
                          _changed = true;
                        });
                      },
                      itemBuilder: (context, i) {
                        final p = _pages[i];
                        return Card(
                          key: ValueKey(p.id),
                          margin: const EdgeInsets.only(bottom: 10),
                          elevation: 0,
                          child: Padding(
                            padding: const EdgeInsets.all(10),
                            child: Row(
                              children: [
                                Container(
                                  width: 62,
                                  height: 78,
                                  color: c.surfaceContainerHighest,
                                  child: PagePreview(
                                    engine: widget.engine,
                                    page: p.spec,
                                    width: 160,
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Page ${i + 1}',
                                        style: Theme.of(
                                          context,
                                        ).textTheme.titleMedium,
                                      ),
                                      Text(
                                        'Original ${p.spec.index + 1} · ${p.spec.turns * 90}°',
                                        style: Theme.of(
                                          context,
                                        ).textTheme.bodySmall,
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Rotate clockwise',
                                  onPressed: _busy
                                      ? null
                                      : () => setState(() {
                                            p.spec = p.spec.rotate();
                                            _changed = true;
                                          }),
                                  icon: const Icon(Icons.rotate_right),
                                ),
                                PopupMenuButton<String>(
                                  enabled: !_busy,
                                  onSelected: (v) {
                                    if (v == 'duplicate') {
                                      setState(() {
                                        _pages.insert(
                                          i + 1,
                                          _EditorPage(_next++, p.spec),
                                        );
                                        _changed = true;
                                      });
                                    }
                                    if (v == 'delete') _remove(i);
                                  },
                                  itemBuilder: (_) => const [
                                    PopupMenuItem(
                                      value: 'duplicate',
                                      child: Text('Duplicate'),
                                    ),
                                    PopupMenuItem(
                                      value: 'delete',
                                      child: Text('Remove page'),
                                    ),
                                  ],
                                ),
                                ReorderableDragStartListener(
                                  index: i,
                                  enabled: !_busy,
                                  child: const Icon(Icons.drag_handle),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    )
                  : Column(
                      children: [
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Center(
                              child: LayoutBuilder(
                                builder: (context, constraints) {
                                  final canvasSize = Size(
                                    constraints.maxWidth,
                                    constraints.maxHeight,
                                  );
                                  return InteractiveViewer(
                                    key: ValueKey(_pages[_current].id),
                                    minScale: .8,
                                    maxScale: 5,
                                    panEnabled: _markMode == _MarkMode.none,
                                    child: Container(
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        boxShadow: [
                                          BoxShadow(
                                            color: Colors.black.withValues(
                                              alpha: .12,
                                            ),
                                            blurRadius: 24,
                                          ),
                                        ],
                                      ),
                                      child: GestureDetector(
                                        behavior: HitTestBehavior.opaque,
                                        onPanStart: _markMode == _MarkMode.none
                                            ? null
                                            : (details) => _beginStroke(details, canvasSize),
                                        onPanUpdate: _markMode == _MarkMode.none
                                            ? null
                                            : (details) => _extendStroke(details, canvasSize),
                                        onPanEnd: _markMode == _MarkMode.none
                                            ? null
                                            : (_) => _finishStroke(),
                                        child: Stack(
                                          children: [
                                            PagePreview(
                                              engine: widget.engine,
                                              page: _pages[_current].spec,
                                              width: 1400,
                                            ),
                                            Positioned.fill(
                                              child: IgnorePointer(
                                                child: CustomPaint(
                                                  painter: _MarkPainter(
                                                    marks: _visibleMarks,
                                                    draft: _draftPoints,
                                                    draftColor: Theme.of(context)
                                                        .colorScheme.primary,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),
                        ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            IconButton(
                              tooltip: 'Previous page',
                              onPressed: _current > 0
                                  ? () {
                                      setState(() => _current--);
                                      _loadCurrentMarks();
                                    }
                                  : null,
                              icon: const Icon(Icons.chevron_left),
                            ),
                            Text(
                              '${_current + 1} / ${_pages.length}',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            IconButton(
                              tooltip: 'Next page',
                              onPressed: _current + 1 < _pages.length
                                  ? () {
                                      setState(() => _current++);
                                      _loadCurrentMarks();
                                    }
                                  : null,
                              icon: const Icon(Icons.chevron_right),
                            ),
                          ],
                        ),
                      ],
                    ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 14),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${_pages.length} ${_pages.length == 1 ? "page" : "pages"} · Original kept',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                    FilledButton.icon(
                      onPressed: _busy ? null : _save,
                      icon: _busy
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.check_rounded),
                      label: Text(widget.saveLabel),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
