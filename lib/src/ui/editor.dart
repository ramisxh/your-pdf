import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../engine/pdf_engine.dart';

typedef SavePages = Future<void> Function(List<PageSpec> pages, String name);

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

  void _load() => _image = widget.engine.render(
        widget.page.path,
        widget.page.index,
        width: widget.width,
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

class PdfEditor extends StatefulWidget {
  const PdfEditor({
    super.key,
    required this.engine,
    required this.initial,
    required this.title,
    required this.onSave,
    this.organize = false,
    this.saveLabel = 'Save a copy',
  });
  final PdfEngine engine;
  final List<PageSpec> initial;
  final String title;
  final SavePages onSave;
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

  @override
  void initState() {
    super.initState();
    _pages = [
      for (var i = 0; i < widget.initial.length; i++)
        _EditorPage(i, widget.initial[i]),
    ];
    _next = _pages.length;
    _organize = widget.organize;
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
      await widget.onSave(_pages.map((p) => p.spec).toList(), name);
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
                              child: InteractiveViewer(
                                key: ValueKey(_pages[_current].id),
                                minScale: .8,
                                maxScale: 5,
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
                                  child: PagePreview(
                                    engine: widget.engine,
                                    page: _pages[_current].spec,
                                    width: 1400,
                                  ),
                                ),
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
                                  ? () => setState(() => _current--)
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
                                  ? () => setState(() => _current++)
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
