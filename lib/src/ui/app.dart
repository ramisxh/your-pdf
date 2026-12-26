import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import '../data/compression.dart';
import '../data/library.dart';
import '../engine/pdf_engine.dart';
import 'editor.dart';
import 'theme.dart';

class YourPdfApp extends StatefulWidget {
  const YourPdfApp({super.key, required this.engine, required this.library});
  final PdfEngine engine;
  final LocalLibrary library;
  @override
  State<YourPdfApp> createState() => _YourPdfAppState();
}

class _YourPdfAppState extends State<YourPdfApp> {
  ThemeMode _mode = ThemeMode.system;

  @override
  void initState() {
    super.initState();
    _restoreTheme();
  }

  Future<void> _restoreTheme() async {
    try {
      final saved = await widget.library.readSetting('themeMode');
      final mode = ThemeMode.values.where((value) => value.name == saved);
      if (mounted && mode.isNotEmpty) setState(() => _mode = mode.first);
    } catch (_) {
      // Keep the system theme if settings cannot be read.
    }
  }

  Future<void> _changeTheme(ThemeMode mode) async {
    setState(() => _mode = mode);
    try {
      await widget.library.writeSetting('themeMode', mode.name);
    } catch (_) {
      // The selected theme still applies for this session if saving fails.
    }
  }
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Your PDF',
        debugShowCheckedModeBanner: false,
        theme: yourTheme(Brightness.light),
        darkTheme: yourTheme(Brightness.dark),
        themeMode: _mode,
        home: Workspace(
          engine: widget.engine,
          library: widget.library,
          themeMode: _mode,
          changeTheme: _changeTheme,
        ),
      );
}

enum _LibrarySort { recent, name, size }

enum PdfTool {
  merge(
    'Merge PDFs',
    'Combine files',
    Icons.layers_outlined,
    Color(0xFFDCD4FF),
  ),
  extract(
    'Extract pages',
    'Keep what matters',
    Icons.content_cut_rounded,
    Color(0xFFF9DFC6),
  ),
  organize(
    'Organize',
    'Reorder or rotate',
    Icons.dashboard_customize_outlined,
    Color(0xFFCBE9DD),
  ),
  compress(
    'Compress',
    'Make it smaller',
    Icons.compress_rounded,
    Color(0xFFDBE6FF),
  ),
  images(
    'Images to PDF',
    'Turn photos into pages',
    Icons.image_outlined,
    Color(0xFFFFDCE5),
  ),
  resize(
    'A4 resize',
    'Ready to print',
    Icons.swap_horiz_rounded,
    Color(0xFFE4E6CC),
  );

  const PdfTool(this.title, this.description, this.icon, this.tint);
  final String title, description;
  final IconData icon;
  final Color tint;
}

class Workspace extends StatefulWidget {
  const Workspace({
    super.key,
    required this.engine,
    required this.library,
    required this.themeMode,
    required this.changeTheme,
  });
  final PdfEngine engine;
  final LocalLibrary library;
  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> changeTheme;
  @override
  State<Workspace> createState() => _WorkspaceState();
}

class _WorkspaceState extends State<Workspace> {
  List<LocalDocument> _docs = [];
  int _tab = 0;
  bool _busy = false;
  String _query = '';
  _LibrarySort _librarySort = _LibrarySort.recent;
  String? _loadError;
  PdfEngine get _engine => widget.engine;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    try {
      final docs = await widget.library.load();
      if (mounted) {
        setState(() {
          _docs = docs;
          _loadError = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _loadError = 'Could not load your local library.');
      }
    }
  }

  void _notice(String message) {
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<T?> _run<T>(Future<T> Function() task) async {
    if (_busy) return null;
    setState(() => _busy = true);
    try {
      return await task();
    } catch (e) {
      _notice('Something went wrong: $e');
      return null;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<List<PlatformFile>> _pick({
    bool multiple = false,
    bool images = false,
  }) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: images ? ['jpg', 'jpeg', 'png'] : ['pdf'],
      allowMultiple: multiple,
    );
    return result?.files.where((file) => file.path != null).toList() ?? [];
  }

  Future<LocalDocument> _import(PlatformFile file) =>
      widget.library.create(file.name, (output) async {
        await File(file.path!).copy(output);
        return _engine.pageCount(output);
      });
  Future<void> _importNew() async {
    final doc = await _run<LocalDocument?>(() async {
      final files = await _pick();
      if (files.isEmpty) return null;
      final doc = await _import(files.first);
      await _refresh();
      return doc;
    });
    if (doc != null && mounted) await _open(doc);
  }

  Future<LocalDocument?> _chooseDoc() async {
    final result = await showModalBottomSheet<Object>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 20),
          children: [
            Text(
              'Choose a PDF',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 12),
            ListTile(
              leading: const Icon(Icons.folder_open_outlined),
              title: const Text('Browse device'),
              onTap: () => Navigator.pop(context, 'browse'),
            ),
            for (final doc in _docs)
              ListTile(
                leading: const Icon(Icons.picture_as_pdf_outlined),
                title: Text(
                  doc.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text('${doc.pages} pages'),
                onTap: () => Navigator.pop(context, doc),
              ),
          ],
        ),
      ),
    );
    if (result is LocalDocument) return result;
    if (result != 'browse') return null;
    return _run<LocalDocument?>(() async {
      final files = await _pick();
      if (files.isEmpty) return null;
      final doc = await _import(files.first);
      await _refresh();
      return doc;
    });
  }

  List<PageSpec> _pages(LocalDocument doc) =>
      List.generate(doc.pages, (index) => PageSpec(doc.path, index));
  Future<void> _open(LocalDocument doc, {bool organize = false}) async {
    await _edit(_pages(doc), doc.name, organize: organize);
  }

  Future<void> _edit(
    List<PageSpec> pages,
    String title, {
    bool organize = true,
    String saveLabel = 'Save a copy',
  }) async {
    if (!mounted || pages.isEmpty) return;
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => PdfEditor(
          engine: _engine,
          initial: pages,
          title: title,
          organize: organize,
          saveLabel: saveLabel,
          onSave: (pages, name) async {
            await widget.library.create(name, (output) async {
              await _engine.assemble(pages, output);
              return _engine.pageCount(output);
            });
            await _refresh();
          },
        ),
      ),
    );
  }

  Future<void> _tool(PdfTool tool) async {
    if (_busy) return;
    if (tool == PdfTool.images || tool == PdfTool.merge) {
      final files = await _run(
        () => _pick(multiple: true, images: tool == PdfTool.images),
      );
      if (files == null || files.isEmpty || !mounted) return;
      if (tool == PdfTool.images) {
        await _run(() async {
          await widget.library.create('Photos.pdf', (output) async {
            await _engine.imagesToPdf(
              files.map((f) => f.path!).toList(),
              output,
            );
            return _engine.pageCount(output);
          });
          await _refresh();
          _notice('Your image PDF is ready.');
        });
      } else {
        if (files.length < 2) {
          _notice('Choose at least two PDF files.');
          return;
        }
        final pages = await _run(() async {
          final result = <PageSpec>[];
          for (final file in files) {
            final count = await _engine.pageCount(file.path!);
            for (var i = 0; i < count; i++) {
              result.add(PageSpec(file.path!, i));
            }
          }
          return result;
        });
        if (pages != null) {
          await _edit(pages, 'Merged PDF', saveLabel: 'Merge & save');
        }
      }
      return;
    }
    final doc = await _chooseDoc();
    if (doc == null || !mounted) return;
    if (tool == PdfTool.organize) {
      await _open(doc, organize: true);
      return;
    }
    if (tool == PdfTool.extract) {
      final range = await showDialog<List<int>>(
        context: context,
        builder: (_) => _ExtractDialog(total: doc.pages),
      );
      if (range == null) return;
      await _edit(
        range.map((i) => PageSpec(doc.path, i)).toList(),
        'Extracted pages',
        saveLabel: 'Extract & save',
      );
      return;
    }
    final a4 = tool == PdfTool.resize;
    final choice = await showDialog<_RasterChoice>(
      context: context,
      builder: (_) => _RasterDialog(a4: a4),
    );
    if (choice == null) return;
    await _run(() async {
      final result = await widget.library.create(
        "${doc.name.replaceFirst(RegExp(r'\.pdf$', caseSensitive: false), '')} - ${a4 ? 'A4' : 'compressed'}.pdf",
        (output) async {
          final targetBytes = choice.targetBytes;
          if (targetBytes != null) {
            await compressToTarget(
              engine: _engine,
              input: doc.path,
              output: output,
              targetBytes: targetBytes,
            );
          } else {
            const widths = [850, 1300, 1800];
            const qualities = [45, 68, 87];
            final preset = choice.preset!;
            await _engine.rasterize(
              doc.path,
              output,
              width: widths[preset],
              quality: qualities[preset],
              a4: a4,
            );
          }
          return _engine.pageCount(output);
        },
      );
      await _refresh();
      final target = choice.targetBytes;
      final message = target == null
          ? (result.bytes < doc.bytes
              ? 'Saved ${formatBytes(doc.bytes - result.bytes)} · ${result.name}'
              : 'Created ${formatBytes(result.bytes)} copy. File was not reduced.')
          : 'Created ${formatBytes(result.bytes)} copy; target was ${formatBytes(target)}${result.bytes <= target ? ' (met)' : ' (not met)'}. Original unchanged.';
      _notice(message);
    });
  }

  Future<void> _docMenu(LocalDocument doc) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.share_outlined),
              title: const Text('Share / Save to Files'),
              onTap: () => Navigator.pop(context, 'share'),
            ),
            ListTile(
              leading: const Icon(Icons.dashboard_customize_outlined),
              title: const Text('Organize pages'),
              onTap: () => Navigator.pop(context, 'edit'),
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: const Text('Remove from Your PDF'),
              onTap: () => Navigator.pop(context, 'delete'),
            ),
            const SizedBox(height: 10),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (action == 'edit') {
      await _open(doc, organize: true);
      return;
    }
    if (action == 'share') {
      final box = context.findRenderObject() as RenderBox?;
      final origin = box != null && box.hasSize
          ? box.localToGlobal(Offset.zero) & box.size
          : const Rect.fromLTWH(0, 0, 1, 1);
      try {
        await Share.shareXFiles([XFile(doc.path)], sharePositionOrigin: origin);
      } catch (e) {
        _notice('Could not share: $e');
      }
      return;
    }
    if (action == 'delete') {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Remove this copy?'),
          content: Text(
            'Delete ${doc.name} from Your PDF. Files outside the app are untouched.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Remove'),
            ),
          ],
        ),
      );
      if (confirm == true) {
        await _run(() async {
          await widget.library.remove(doc);
          await _refresh();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: c.primaryContainer,
                borderRadius: BorderRadius.circular(13),
              ),
              child: Icon(
                Icons.description_outlined,
                color: c.onPrimaryContainer,
              ),
            ),
            const SizedBox(width: 9),
            Text('your', style: Theme.of(context).textTheme.titleLarge),
            Text(
              'pdf.',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(color: c.primary),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Import PDF',
            onPressed: _busy ? null : _importNew,
            icon: const Icon(Icons.add_circle_outline_rounded),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Stack(
        children: [
          AbsorbPointer(
            absorbing: _busy,
            child: switch (_tab) {
              0 => _home(),
              1 => _toolScreen(),
              2 => _library(),
              _ => _settings(),
            },
          ),
          if (_busy)
            Positioned.fill(
              child: ColoredBox(
                color: Colors.black.withValues(alpha: .30),
                child: Center(
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(22),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircularProgressIndicator(color: c.primary),
                          const SizedBox(width: 16),
                          const Text('Working on your PDF…'),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: _busy ? null : (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.grid_view_outlined),
            selectedIcon: Icon(Icons.grid_view_rounded),
            label: 'Tools',
          ),
          NavigationDestination(
            icon: Icon(Icons.folder_outlined),
            selectedIcon: Icon(Icons.folder_rounded),
            label: 'Files',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings_rounded),
            label: 'Settings',
          ),
        ],
      ),
    );
  }

  Widget _home() => ListView(
        padding: const EdgeInsets.fromLTRB(22, 16, 22, 28),
        children: [
          Text(
            'Make space for\nbetter work.',
            style: Theme.of(context).textTheme.headlineLarge,
          ),
          const SizedBox(height: 9),
          Text(
            'Your documents. Your rules.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 25),
          _ImportCard(onTap: _importNew),
          const SizedBox(height: 27),
          Row(
            children: [
              Text('Quick tools',
                  style: Theme.of(context).textTheme.headlineSmall),
              const Spacer(),
              TextButton(
                onPressed: () => setState(() => _tab = 1),
                child: const Text('All tools'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _toolGrid(PdfTool.values.take(4).toList()),
          const SizedBox(height: 25),
          Row(
            children: [
              Text(
                'Recent files',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const Spacer(),
              TextButton(
                onPressed: () => setState(() => _tab = 2),
                child: const Text('See all'),
              ),
            ],
          ),
          if (_loadError != null) Text(_loadError!),
          if (_docs.isEmpty)
            _empty()
          else
            for (final doc in _docs.take(3)) _docTile(doc),
        ],
      );

  Widget _toolScreen() => ListView(
        padding: const EdgeInsets.fromLTRB(22, 16, 22, 28),
        children: [
          Text('Tools', style: Theme.of(context).textTheme.headlineLarge),
          const SizedBox(height: 8),
          const Text('Everything you need, nothing you don’t.'),
          const SizedBox(height: 25),
          _toolGrid(PdfTool.values),
        ],
      );

  Widget _toolGrid(List<PdfTool> tools) => LayoutBuilder(
        builder: (context, constraints) {
          final cols = constraints.maxWidth >= 680 ? 3 : 2;
          return GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: tools.length,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: cols,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              mainAxisExtent: 138,
            ),
            itemBuilder: (context, i) {
              final item = tools[i];
              return _ToolCard(tool: item, onTap: () => _tool(item));
            },
          );
        },
      );

  Widget _library() {
    final docs = _docs
        .where((doc) => doc.name.toLowerCase().contains(_query.toLowerCase()))
        .toList()
      ..sort((a, b) => switch (_librarySort) {
            _LibrarySort.recent => b.created.compareTo(a.created),
            _LibrarySort.name => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
            _LibrarySort.size => b.bytes.compareTo(a.bytes),
          });
    return ListView(
      padding: const EdgeInsets.fromLTRB(22, 16, 22, 28),
      children: [
        Row(
          children: [
            Text(
              'Your files',
              style: Theme.of(context).textTheme.headlineLarge,
            ),
            const Spacer(),
            PopupMenuButton<_LibrarySort>(
              tooltip: 'Sort files',
              initialValue: _librarySort,
              onSelected: (value) => setState(() => _librarySort = value),
              itemBuilder: (context) => const [
                PopupMenuItem(value: _LibrarySort.recent, child: Text('Recently added')),
                PopupMenuItem(value: _LibrarySort.name, child: Text('Name A–Z')),
                PopupMenuItem(value: _LibrarySort.size, child: Text('Largest first')),
              ],
              icon: const Icon(Icons.sort_rounded),
            ),
            IconButton.filledTonal(
              onPressed: _importNew,
              icon: const Icon(Icons.add),
              tooltip: 'Import',
            ),
          ],
        ),
        const SizedBox(height: 16),
        TextField(
          onChanged: (v) => setState(() => _query = v),
          decoration: const InputDecoration(
            hintText: 'Find a PDF',
            prefixIcon: Icon(Icons.search_rounded),
          ),
        ),
        const SizedBox(height: 16),
        if (_loadError != null) Text(_loadError!),
        if (docs.isEmpty)
          _empty(search: _query.isNotEmpty)
        else
          for (final doc in docs) _docTile(doc),
      ],
    );
  }

  Widget _docTile(LocalDocument doc) => Card(
        elevation: 0,
        margin: const EdgeInsets.only(bottom: 9),
        child: ListTile(
          onTap: () => _open(doc),
          contentPadding:
              const EdgeInsets.symmetric(vertical: 7, horizontal: 12),
          leading: SizedBox(
            width: 45,
            height: 56,
            child: PagePreview(
              engine: _engine,
              page: PageSpec(doc.path, 0),
              width: 120,
            ),
          ),
          title: Text(
            doc.name,
            overflow: TextOverflow.ellipsis,
            maxLines: 1,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          subtitle: Text(
            '${doc.pages} ${doc.pages == 1 ? "page" : "pages"} · ${formatBytes(doc.bytes)}',
          ),
          trailing: IconButton(
            tooltip: 'File options',
            onPressed: () => _docMenu(doc),
            icon: const Icon(Icons.more_horiz_rounded),
          ),
        ),
      );

  Widget _empty({bool search = false}) => Container(
        padding: const EdgeInsets.all(28),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Column(
          children: [
            Icon(
              search ? Icons.search_off_outlined : Icons.folder_open_outlined,
              size: 34,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 12),
            Text(
              search ? 'No matching files' : 'A fresh start',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 5),
            Text(
              search
                  ? 'Try a different search.'
                  : 'Import a PDF and it will appear here.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (!search)
              TextButton(
                  onPressed: _importNew, child: const Text('Import PDF')),
          ],
        ),
      );

  Widget _settings() => ListView(
        padding: const EdgeInsets.fromLTRB(22, 16, 22, 28),
        children: [
          Text('Settings', style: Theme.of(context).textTheme.headlineLarge),
          const SizedBox(height: 25),
          Text('Appearance', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 10),
          SegmentedButton<ThemeMode>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: ThemeMode.system, label: Text('System')),
              ButtonSegment(value: ThemeMode.light, label: Text('Light')),
              ButtonSegment(value: ThemeMode.dark, label: Text('Dark')),
            ],
            selected: {widget.themeMode},
            onSelectionChanged: (v) => widget.changeTheme(v.first),
          ),
          const SizedBox(height: 25),
          Card(
            elevation: 0,
            child: ListTile(
              leading: Icon(
                Icons.lock_outline,
                color: Theme.of(context).colorScheme.primary,
              ),
              title: const Text('Private by design'),
              subtitle: const Text(
                'PDFs are processed on your device. No account or upload required.',
              ),
            ),
          ),
          Card(
            elevation: 0,
            child: const ListTile(
              leading: Icon(Icons.info_outline),
              title: Text('Your PDF'),
              subtitle: Text('Version 0.1.0 · Mobile MVP'),
            ),
          ),
        ],
      );
}

class _ImportCard extends StatelessWidget {
  const _ImportCard({required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: 'Open a PDF',
        child: Material(
          color: const Color(0xFF252134),
          borderRadius: BorderRadius.circular(26),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(26),
            child: Padding(
              padding: const EdgeInsets.all(23),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.add_circle_outline,
                          color: Color(0xFFC7BAFF),
                          size: 29,
                        ),
                        const SizedBox(height: 15),
                        const Text(
                          'Open a PDF',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 25,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -.7,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Choose from your device',
                          style: TextStyle(color: Color(0xFFCFC8DF)),
                        ),
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 15,
                            vertical: 9,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFC7BAFF),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Get started',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF252134),
                                ),
                              ),
                              SizedBox(width: 5),
                              Icon(
                                Icons.arrow_forward,
                                color: Color(0xFF252134),
                                size: 18,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  const _PaperArt(),
                ],
              ),
            ),
          ),
        ),
      );
}

class _PaperArt extends StatelessWidget {
  const _PaperArt();
  @override
  Widget build(BuildContext context) => SizedBox(
        width: 96,
        height: 120,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Transform.rotate(
              angle: -.13,
              child: Container(
                width: 73,
                height: 99,
                decoration: BoxDecoration(
                  color: const Color(0xFF8A77D4),
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
            Transform.rotate(
              angle: .13,
              child: Container(
                width: 75,
                height: 100,
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8F6F0),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.picture_as_pdf_rounded,
                      color: Color(0xFF6C59C4),
                      size: 26,
                    ),
                    const SizedBox(height: 11),
                    for (final width in [42.0, 32.0, 40.0]) ...[
                      Container(
                        width: width,
                        height: 4,
                        decoration: BoxDecoration(
                          color: const Color(0xFFDAD5E5),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const SizedBox(height: 5),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      );
}

class _ToolCard extends StatelessWidget {
  const _ToolCard({required this.tool, required this.onTap});
  final PdfTool tool;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surface,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: tool.tint,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(
                  tool.icon,
                  color: const Color(0xFF302940),
                  size: 23,
                ),
              ),
              const Spacer(),
              Text(
                tool.title,
                style: theme.textTheme.titleMedium,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 3),
              Text(
                tool.description,
                style: theme.textTheme.bodySmall,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ExtractDialog extends StatefulWidget {
  const _ExtractDialog({required this.total});
  final int total;
  @override
  State<_ExtractDialog> createState() => _ExtractDialogState();
}

class _ExtractDialogState extends State<_ExtractDialog> {
  final _range = TextEditingController();
  String? _error;
  @override
  void dispose() {
    _range.dispose();
    super.dispose();
  }

  void _submit() {
    try {
      final result = <int>{};
      for (final part in _range.text.split(',')) {
        final bounds =
            part.trim().split('-').map((v) => int.parse(v.trim())).toList();
        if (bounds.length > 2 ||
            bounds.first < 1 ||
            bounds.last > widget.total ||
            bounds.first > bounds.last) {
          throw const FormatException();
        }
        for (var i = bounds.first; i <= bounds.last; i++) {
          result.add(i - 1);
        }
      }
      if (result.isEmpty) throw const FormatException();
      Navigator.pop(context, result.toList());
    } catch (_) {
      setState(() => _error = 'Enter page numbers from 1 to ${widget.total}.');
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Extract pages'),
        content: TextField(
          controller: _range,
          autofocus: true,
          decoration: InputDecoration(
            labelText: 'Pages (1–${widget.total})',
            hintText: '1, 3-5',
            errorText: _error,
          ),
          keyboardType: TextInputType.text,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(onPressed: _submit, child: const Text('Continue')),
        ],
      );
}

class _RasterChoice {
  const _RasterChoice({this.preset, this.targetBytes});
  final int? preset;
  final int? targetBytes;
}

class _RasterDialog extends StatefulWidget {
  const _RasterDialog({required this.a4});
  final bool a4;
  @override
  State<_RasterDialog> createState() => _RasterDialogState();
}

class _RasterDialogState extends State<_RasterDialog> {
  int _preset = 1;
  bool _useTarget = false;
  final _targetMb = TextEditingController(text: '2');
  String? _error;

  @override
  void dispose() {
    _targetMb.dispose();
    super.dispose();
  }

  void _submit() {
    int? targetBytes;
    if (_useTarget) {
      final mb = double.tryParse(_targetMb.text.trim());
      if (mb == null || mb < 0.1 || mb > 1024) {
        setState(() => _error = 'Enter a target from 0.1 to 1024 MB.');
        return;
      }
      targetBytes = (mb * 1024 * 1024).round();
    }
    Navigator.pop(
      context,
      _RasterChoice(preset: _useTarget ? null : _preset, targetBytes: targetBytes),
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.a4 ? 'Create an A4 copy' : 'Compress a copy'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'This converts pages to images. Text selection, links and form fields will be lost. Your original stays unchanged.',
              ),
              const SizedBox(height: 12),
              for (final e in [
                'Smallest file',
                'Balanced',
                'Higher quality',
              ].asMap().entries)
                RadioListTile<int>(
                  contentPadding: EdgeInsets.zero,
                  value: e.key,
                  groupValue: _preset,
                  title: Text(e.value),
                  onChanged: _useTarget ? null : (v) => setState(() => _preset = v!),
                ),
              if (!widget.a4) ...[
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Target file size'),
                  value: _useTarget,
                  onChanged: (value) => setState(() => _useTarget = value),
                ),
                if (_useTarget)
                  TextField(
                    controller: _targetMb,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: 'Target size (MB)',
                      errorText: _error,
                    ),
                  ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: _submit,
            child: const Text('Create copy'),
          ),
        ],
      );
}
, caseSensitive: false), '')} - ${a4 ? 'A4' : 'compressed'}.pdf',
        (output) async {
          final targetBytes = choice.targetBytes;
          if (targetBytes != null) {
            await compressToTarget(
              engine: _engine,
              input: doc.path,
              output: output,
              targetBytes: targetBytes,
            );
          } else {
            const widths = [850, 1300, 1800];
            const qualities = [45, 68, 87];
            final preset = choice.preset!;
            await _engine.rasterize(
              doc.path,
              output,
              width: widths[preset],
              quality: qualities[preset],
              a4: a4,
            );
          }
          return _engine.pageCount(output);
        },
      );
      await _refresh();
      final target = choice.targetBytes;
      final message = target == null
          ? (result.bytes < doc.bytes
              ? 'Saved ${formatBytes(doc.bytes - result.bytes)} · ${result.name}'
              : 'Created ${formatBytes(result.bytes)} copy. File was not reduced.')
          : 'Created ${formatBytes(result.bytes)} copy; target was ${formatBytes(target)}${result.bytes <= target ? ' (met)' : ' (not met)'}. Original unchanged.';
      _notice(message);
    });
  }

  Future<void> _docMenu(LocalDocument doc) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.share_outlined),
              title: const Text('Share / Save to Files'),
              onTap: () => Navigator.pop(context, 'share'),
            ),
            ListTile(
              leading: const Icon(Icons.dashboard_customize_outlined),
              title: const Text('Organize pages'),
              onTap: () => Navigator.pop(context, 'edit'),
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: const Text('Remove from Your PDF'),
              onTap: () => Navigator.pop(context, 'delete'),
            ),
            const SizedBox(height: 10),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (action == 'edit') {
      await _open(doc, organize: true);
      return;
    }
    if (action == 'share') {
      final box = context.findRenderObject() as RenderBox?;
      final origin = box != null && box.hasSize
          ? box.localToGlobal(Offset.zero) & box.size
          : const Rect.fromLTWH(0, 0, 1, 1);
      try {
        await Share.shareXFiles([XFile(doc.path)], sharePositionOrigin: origin);
      } catch (e) {
        _notice('Could not share: $e');
      }
      return;
    }
    if (action == 'delete') {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Remove this copy?'),
          content: Text(
            'Delete ${doc.name} from Your PDF. Files outside the app are untouched.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Remove'),
            ),
          ],
        ),
      );
      if (confirm == true) {
        await _run(() async {
          await widget.library.remove(doc);
          await _refresh();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: c.primaryContainer,
                borderRadius: BorderRadius.circular(13),
              ),
              child: Icon(
                Icons.description_outlined,
                color: c.onPrimaryContainer,
              ),
            ),
            const SizedBox(width: 9),
            Text('your', style: Theme.of(context).textTheme.titleLarge),
            Text(
              'pdf.',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(color: c.primary),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Import PDF',
            onPressed: _busy ? null : _importNew,
            icon: const Icon(Icons.add_circle_outline_rounded),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Stack(
        children: [
          AbsorbPointer(
            absorbing: _busy,
            child: switch (_tab) {
              0 => _home(),
              1 => _toolScreen(),
              2 => _library(),
              _ => _settings(),
            },
          ),
          if (_busy)
            Positioned.fill(
              child: ColoredBox(
                color: Colors.black.withValues(alpha: .30),
                child: Center(
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(22),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircularProgressIndicator(color: c.primary),
                          const SizedBox(width: 16),
                          const Text('Working on your PDF…'),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: _busy ? null : (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.grid_view_outlined),
            selectedIcon: Icon(Icons.grid_view_rounded),
            label: 'Tools',
          ),
          NavigationDestination(
            icon: Icon(Icons.folder_outlined),
            selectedIcon: Icon(Icons.folder_rounded),
            label: 'Files',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings_rounded),
            label: 'Settings',
          ),
        ],
      ),
    );
  }

  Widget _home() => ListView(
        padding: const EdgeInsets.fromLTRB(22, 16, 22, 28),
        children: [
          Text(
            'Make space for\nbetter work.',
            style: Theme.of(context).textTheme.headlineLarge,
          ),
          const SizedBox(height: 9),
          Text(
            'Your documents. Your rules.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 25),
          _ImportCard(onTap: _importNew),
          const SizedBox(height: 27),
          Row(
            children: [
              Text('Quick tools',
                  style: Theme.of(context).textTheme.headlineSmall),
              const Spacer(),
              TextButton(
                onPressed: () => setState(() => _tab = 1),
                child: const Text('All tools'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _toolGrid(PdfTool.values.take(4).toList()),
          const SizedBox(height: 25),
          Row(
            children: [
              Text(
                'Recent files',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const Spacer(),
              TextButton(
                onPressed: () => setState(() => _tab = 2),
                child: const Text('See all'),
              ),
            ],
          ),
          if (_loadError != null) Text(_loadError!),
          if (_docs.isEmpty)
            _empty()
          else
            for (final doc in _docs.take(3)) _docTile(doc),
        ],
      );

  Widget _toolScreen() => ListView(
        padding: const EdgeInsets.fromLTRB(22, 16, 22, 28),
        children: [
          Text('Tools', style: Theme.of(context).textTheme.headlineLarge),
          const SizedBox(height: 8),
          const Text('Everything you need, nothing you don’t.'),
          const SizedBox(height: 25),
          _toolGrid(PdfTool.values),
        ],
      );

  Widget _toolGrid(List<PdfTool> tools) => LayoutBuilder(
        builder: (context, constraints) {
          final cols = constraints.maxWidth >= 680 ? 3 : 2;
          return GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: tools.length,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: cols,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              mainAxisExtent: 138,
            ),
            itemBuilder: (context, i) {
              final item = tools[i];
              return _ToolCard(tool: item, onTap: () => _tool(item));
            },
          );
        },
      );

  Widget _library() {
    final docs = _docs
        .where((doc) => doc.name.toLowerCase().contains(_query.toLowerCase()))
        .toList()
      ..sort((a, b) => switch (_librarySort) {
            _LibrarySort.recent => b.created.compareTo(a.created),
            _LibrarySort.name => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
            _LibrarySort.size => b.bytes.compareTo(a.bytes),
          });
    return ListView(
      padding: const EdgeInsets.fromLTRB(22, 16, 22, 28),
      children: [
        Row(
          children: [
            Text(
              'Your files',
              style: Theme.of(context).textTheme.headlineLarge,
            ),
            const Spacer(),
            PopupMenuButton<_LibrarySort>(
              tooltip: 'Sort files',
              initialValue: _librarySort,
              onSelected: (value) => setState(() => _librarySort = value),
              itemBuilder: (context) => const [
                PopupMenuItem(value: _LibrarySort.recent, child: Text('Recently added')),
                PopupMenuItem(value: _LibrarySort.name, child: Text('Name A–Z')),
                PopupMenuItem(value: _LibrarySort.size, child: Text('Largest first')),
              ],
              icon: const Icon(Icons.sort_rounded),
            ),
            IconButton.filledTonal(
              onPressed: _importNew,
              icon: const Icon(Icons.add),
              tooltip: 'Import',
            ),
          ],
        ),
        const SizedBox(height: 16),
        TextField(
          onChanged: (v) => setState(() => _query = v),
          decoration: const InputDecoration(
            hintText: 'Find a PDF',
            prefixIcon: Icon(Icons.search_rounded),
          ),
        ),
        const SizedBox(height: 16),
        if (_loadError != null) Text(_loadError!),
        if (docs.isEmpty)
          _empty(search: _query.isNotEmpty)
        else
          for (final doc in docs) _docTile(doc),
      ],
    );
  }

  Widget _docTile(LocalDocument doc) => Card(
        elevation: 0,
        margin: const EdgeInsets.only(bottom: 9),
        child: ListTile(
          onTap: () => _open(doc),
          contentPadding:
              const EdgeInsets.symmetric(vertical: 7, horizontal: 12),
          leading: SizedBox(
            width: 45,
            height: 56,
            child: PagePreview(
              engine: _engine,
              page: PageSpec(doc.path, 0),
              width: 120,
            ),
          ),
          title: Text(
            doc.name,
            overflow: TextOverflow.ellipsis,
            maxLines: 1,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          subtitle: Text(
            '${doc.pages} ${doc.pages == 1 ? "page" : "pages"} · ${formatBytes(doc.bytes)}',
          ),
          trailing: IconButton(
            tooltip: 'File options',
            onPressed: () => _docMenu(doc),
            icon: const Icon(Icons.more_horiz_rounded),
          ),
        ),
      );

  Widget _empty({bool search = false}) => Container(
        padding: const EdgeInsets.all(28),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Column(
          children: [
            Icon(
              search ? Icons.search_off_outlined : Icons.folder_open_outlined,
              size: 34,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 12),
            Text(
              search ? 'No matching files' : 'A fresh start',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 5),
            Text(
              search
                  ? 'Try a different search.'
                  : 'Import a PDF and it will appear here.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (!search)
              TextButton(
                  onPressed: _importNew, child: const Text('Import PDF')),
          ],
        ),
      );

  Widget _settings() => ListView(
        padding: const EdgeInsets.fromLTRB(22, 16, 22, 28),
        children: [
          Text('Settings', style: Theme.of(context).textTheme.headlineLarge),
          const SizedBox(height: 25),
          Text('Appearance', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 10),
          SegmentedButton<ThemeMode>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: ThemeMode.system, label: Text('System')),
              ButtonSegment(value: ThemeMode.light, label: Text('Light')),
              ButtonSegment(value: ThemeMode.dark, label: Text('Dark')),
            ],
            selected: {widget.themeMode},
            onSelectionChanged: (v) => widget.changeTheme(v.first),
          ),
          const SizedBox(height: 25),
          Card(
            elevation: 0,
            child: ListTile(
              leading: Icon(
                Icons.lock_outline,
                color: Theme.of(context).colorScheme.primary,
              ),
              title: const Text('Private by design'),
              subtitle: const Text(
                'PDFs are processed on your device. No account or upload required.',
              ),
            ),
          ),
          Card(
            elevation: 0,
            child: const ListTile(
              leading: Icon(Icons.info_outline),
              title: Text('Your PDF'),
              subtitle: Text('Version 0.1.0 · Mobile MVP'),
            ),
          ),
        ],
      );
}

class _ImportCard extends StatelessWidget {
  const _ImportCard({required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: 'Open a PDF',
        child: Material(
          color: const Color(0xFF252134),
          borderRadius: BorderRadius.circular(26),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(26),
            child: Padding(
              padding: const EdgeInsets.all(23),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.add_circle_outline,
                          color: Color(0xFFC7BAFF),
                          size: 29,
                        ),
                        const SizedBox(height: 15),
                        const Text(
                          'Open a PDF',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 25,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -.7,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Choose from your device',
                          style: TextStyle(color: Color(0xFFCFC8DF)),
                        ),
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 15,
                            vertical: 9,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFC7BAFF),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Get started',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF252134),
                                ),
                              ),
                              SizedBox(width: 5),
                              Icon(
                                Icons.arrow_forward,
                                color: Color(0xFF252134),
                                size: 18,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  const _PaperArt(),
                ],
              ),
            ),
          ),
        ),
      );
}

class _PaperArt extends StatelessWidget {
  const _PaperArt();
  @override
  Widget build(BuildContext context) => SizedBox(
        width: 96,
        height: 120,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Transform.rotate(
              angle: -.13,
              child: Container(
                width: 73,
                height: 99,
                decoration: BoxDecoration(
                  color: const Color(0xFF8A77D4),
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
            Transform.rotate(
              angle: .13,
              child: Container(
                width: 75,
                height: 100,
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8F6F0),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.picture_as_pdf_rounded,
                      color: Color(0xFF6C59C4),
                      size: 26,
                    ),
                    const SizedBox(height: 11),
                    for (final width in [42.0, 32.0, 40.0]) ...[
                      Container(
                        width: width,
                        height: 4,
                        decoration: BoxDecoration(
                          color: const Color(0xFFDAD5E5),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const SizedBox(height: 5),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      );
}

class _ToolCard extends StatelessWidget {
  const _ToolCard({required this.tool, required this.onTap});
  final PdfTool tool;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surface,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: tool.tint,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(
                  tool.icon,
                  color: const Color(0xFF302940),
                  size: 23,
                ),
              ),
              const Spacer(),
              Text(
                tool.title,
                style: theme.textTheme.titleMedium,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 3),
              Text(
                tool.description,
                style: theme.textTheme.bodySmall,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ExtractDialog extends StatefulWidget {
  const _ExtractDialog({required this.total});
  final int total;
  @override
  State<_ExtractDialog> createState() => _ExtractDialogState();
}

class _ExtractDialogState extends State<_ExtractDialog> {
  final _range = TextEditingController();
  String? _error;
  @override
  void dispose() {
    _range.dispose();
    super.dispose();
  }

  void _submit() {
    try {
      final result = <int>{};
      for (final part in _range.text.split(',')) {
        final bounds =
            part.trim().split('-').map((v) => int.parse(v.trim())).toList();
        if (bounds.length > 2 ||
            bounds.first < 1 ||
            bounds.last > widget.total ||
            bounds.first > bounds.last) {
          throw const FormatException();
        }
        for (var i = bounds.first; i <= bounds.last; i++) {
          result.add(i - 1);
        }
      }
      if (result.isEmpty) throw const FormatException();
      Navigator.pop(context, result.toList());
    } catch (_) {
      setState(() => _error = 'Enter page numbers from 1 to ${widget.total}.');
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Extract pages'),
        content: TextField(
          controller: _range,
          autofocus: true,
          decoration: InputDecoration(
            labelText: 'Pages (1–${widget.total})',
            hintText: '1, 3-5',
            errorText: _error,
          ),
          keyboardType: TextInputType.text,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(onPressed: _submit, child: const Text('Continue')),
        ],
      );
}

class _RasterChoice {
  const _RasterChoice({this.preset, this.targetBytes});
  final int? preset;
  final int? targetBytes;
}

class _RasterDialog extends StatefulWidget {
  const _RasterDialog({required this.a4});
  final bool a4;
  @override
  State<_RasterDialog> createState() => _RasterDialogState();
}

class _RasterDialogState extends State<_RasterDialog> {
  int _preset = 1;
  bool _useTarget = false;
  final _targetMb = TextEditingController(text: '2');
  String? _error;

  @override
  void dispose() {
    _targetMb.dispose();
    super.dispose();
  }

  void _submit() {
    int? targetBytes;
    if (_useTarget) {
      final mb = double.tryParse(_targetMb.text.trim());
      if (mb == null || mb < 0.1 || mb > 1024) {
        setState(() => _error = 'Enter a target from 0.1 to 1024 MB.');
        return;
      }
      targetBytes = (mb * 1024 * 1024).round();
    }
    Navigator.pop(
      context,
      _RasterChoice(preset: _useTarget ? null : _preset, targetBytes: targetBytes),
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.a4 ? 'Create an A4 copy' : 'Compress a copy'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'This converts pages to images. Text selection, links and form fields will be lost. Your original stays unchanged.',
              ),
              const SizedBox(height: 12),
              for (final e in [
                'Smallest file',
                'Balanced',
                'Higher quality',
              ].asMap().entries)
                RadioListTile<int>(
                  contentPadding: EdgeInsets.zero,
                  value: e.key,
                  groupValue: _preset,
                  title: Text(e.value),
                  onChanged: _useTarget ? null : (v) => setState(() => _preset = v!),
                ),
              if (!widget.a4) ...[
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Target file size'),
                  value: _useTarget,
                  onChanged: (value) => setState(() => _useTarget = value),
                ),
                if (_useTarget)
                  TextField(
                    controller: _targetMb,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: 'Target size (MB)',
                      errorText: _error,
                    ),
                  ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: _submit,
            child: const Text('Create copy'),
          ),
        ],
      );
}
