import 'dart:io';
import 'dart:typed_data';

/// A small LRU cache for rendered page thumbnails.
///
/// File size and modification time are part of the key, so replacing a PDF
/// invalidates old pixels without requiring callers to coordinate invalidation.
class ThumbnailCache {
  ThumbnailCache({this.maxBytes = 24 * 1024 * 1024})
      : assert(maxBytes > 0);

  final int maxBytes;
  final Map<_ThumbnailKey, Uint8List> _entries = {};
  final Map<_ThumbnailKey, Future<Uint8List>> _pending = {};
  int _usedBytes = 0;

  int get usedBytes => _usedBytes;
  int get length => _entries.length;

  Future<Uint8List> get({
    required String path,
    required int page,
    required int width,
    required Future<Uint8List> Function() render,
  }) async {
    final stat = await File(path).stat();
    final key = _ThumbnailKey(
      path,
      stat.size,
      stat.modified.microsecondsSinceEpoch,
      page,
      width,
    );
    final cached = _entries.remove(key);
    if (cached != null) {
      _entries[key] = cached;
      return cached;
    }
    final pending = _pending[key];
    if (pending != null) return pending;

    final future = render();
    _pending[key] = future;
    try {
      final bytes = await future;
      if (bytes.lengthInBytes <= maxBytes) {
        while (_usedBytes + bytes.lengthInBytes > maxBytes && _entries.isNotEmpty) {
          final oldest = _entries.keys.first;
          _usedBytes -= _entries.remove(oldest)!.lengthInBytes;
        }
        _entries[key] = bytes;
        _usedBytes += bytes.lengthInBytes;
      }
      return bytes;
    } finally {
      _pending.remove(key);
    }
  }

  void invalidate(String path) {
    final keys = _entries.keys.where((key) => key.path == path).toList();
    for (final key in keys) {
      _usedBytes -= _entries.remove(key)!.lengthInBytes;
    }
  }

  void clear() {
    _entries.clear();
    _pending.clear();
    _usedBytes = 0;
  }
}

class _ThumbnailKey {
  const _ThumbnailKey(this.path, this.size, this.modified, this.page, this.width);

  final String path;
  final int size;
  final int modified;
  final int page;
  final int width;

  @override
  bool operator ==(Object other) =>
      other is _ThumbnailKey &&
      other.path == path &&
      other.size == size &&
      other.modified == modified &&
      other.page == page &&
      other.width == width;

  @override
  int get hashCode => Object.hash(path, size, modified, page, width);
}

final thumbnailCache = ThumbnailCache();
