import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'package:media_library/media_library.dart';
import 'package:memory_app/widgets/media_preview.dart';
import 'package:memory_domain/memory_domain.dart';

/// Progressive media pipeline for the fullscreen viewer (ADR media loading
/// contract):
///
///   thumb(360) immediately -> preview(2200) replaces seamlessly
///   prefetch window: N-1 / N / N+1 previews, no N+2
///   byte budget: preview LRU <= [previewMaxEntries], thumb LRU <= [thumbMaxEntries]
///   requests outside the window are cancelled through the repository.
class ViewerMediaLoader extends ChangeNotifier {
  ViewerMediaLoader({
    required this.repository,
    required this.assets,
    this.previewMaxEntries = 3,
    this.thumbMaxEntries = 30,
    this.previewPixelSize = viewerPreviewSize,
    this.thumbPixelSize = gridPreviewSize,
  });

  final MediaRepository repository;
  final List<MediaAsset> assets;
  final int previewMaxEntries;
  final int thumbMaxEntries;
  final int previewPixelSize;
  final int thumbPixelSize;

  final LinkedHashMap<int, Uint8List> _thumbs = LinkedHashMap();
  final LinkedHashMap<int, Uint8List> _previews = LinkedHashMap();
  final Map<int, String> _previewRequests = {};
  final Map<int, String> _thumbRequests = {};
  final Set<int> _previewFailed = {};
  static int _nextRequest = 0;

  Uint8List? thumbFor(int index) => _thumbs[index];
  Uint8List? previewFor(int index) => _previews[index];
  bool get hasAssets => assets.isNotEmpty;
  bool isPreviewFailed(int index) => _previewFailed.contains(index);
  bool get isPreviewInFlight => _previewRequests.isNotEmpty;

  /// Makes [index] the focus: guarantees thumb + preview for the window and
  /// cancels/evicts everything outside it. Called on open and page change.
  void focus(int index) {
    final window = [
      for (final i in [index, index - 1, index + 1])
        if (i >= 0 && i < assets.length) i,
    ];
    _cancelOutside(_previewRequests, window);
    _cancelOutside(_thumbRequests, window);
    _previewFailed.retainAll(window);
    for (final i in window) {
      final type = assets[i].type;
      if (type != MediaType.image && type != MediaType.livePhoto) continue;
      _load(i, preview: false);
      _load(i, preview: true);
    }
  }

  Future<Uint8List?> retryPreview(int index) {
    _previewFailed.remove(index);
    return _load(index, preview: true);
  }

  Future<Uint8List?> _load(int index, {required bool preview}) async {
    final cache = preview ? _previews : _thumbs;
    final pending = preview ? _previewRequests : _thumbRequests;
    final cached = cache.remove(index);
    if (cached != null) {
      cache[index] = cached;
      return cached;
    }
    if (pending.containsKey(index) ||
        (preview && _previewFailed.contains(index))) {
      return null;
    }
    final id = 'viewer-${preview ? 'preview' : 'thumb'}-${++_nextRequest}';
    pending[index] = id;
    Uint8List? bytes;
    try {
      final assetId = assets[index].id;
      bytes = preview
          ? await repository.loadPreview(
              assetId,
              maxPixelSize: previewPixelSize,
              requestId: id,
            )
          : await repository.loadThumbnail(
              assetId,
              size: thumbPixelSize,
              requestId: id,
            );
    } on Object {
      bytes = null;
    }
    // PhotoKit can finish after cancellation, including after reopening the
    // same photo or closing the route. Only its current request can publish.
    if (pending[index] != id) return null;
    pending.remove(index);
    if (bytes != null && bytes.isNotEmpty) {
      cache[index] = bytes;
      if (cache.length > (preview ? previewMaxEntries : thumbMaxEntries)) {
        cache.remove(cache.keys.first);
      }
    } else if (preview) {
      _previewFailed.add(index);
    }
    notifyListeners();
    return bytes;
  }

  void _cancelOutside(Map<int, String> requests, List<int> window) {
    for (final index in requests.keys.toList()) {
      if (window.contains(index)) continue;
      final id = requests.remove(index)!;
      repository.cancelThumbnailRequest(id);
    }
  }

  @override
  void dispose() {
    for (final requestId in _previewRequests.values) {
      repository.cancelThumbnailRequest(requestId);
    }
    for (final requestId in _thumbRequests.values) {
      repository.cancelThumbnailRequest(requestId);
    }
    _previewRequests.clear();
    _thumbRequests.clear();
    super.dispose();
  }
}
