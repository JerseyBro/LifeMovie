import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter/services.dart';
import 'package:media_library/media_library.dart';
import 'package:memory_app/l10n/app_localizations.dart';
import 'package:memory_domain/memory_domain.dart';

/// The focused thumbnail sits at the center of the strip. Dragging the strip
/// selects the item crossing the center; tapping a thumbnail selects it directly.
class ViewerFilmstrip extends StatefulWidget {
  const ViewerFilmstrip({
    super.key,
    required this.repository,
    required this.assets,
    required this.currentIndex,
    required this.onIndexSelected,
  });

  final MediaRepository repository;
  final List<MediaAsset> assets;
  final int currentIndex;
  final ValueChanged<int> onIndexSelected;

  @override
  State<ViewerFilmstrip> createState() => _ViewerFilmstripState();
}

class _ViewerFilmstripState extends State<ViewerFilmstrip> {
  static const double _itemExtent = 50;

  late final ScrollController _scrollController;
  late int _selectedIndex;
  bool _scrubbing = false;
  bool _centerScheduled = false;

  @override
  void initState() {
    super.initState();
    _selectedIndex = widget.currentIndex;
    _scrollController = ScrollController(
      initialScrollOffset: _selectedIndex * _itemExtent,
      keepScrollOffset: false,
    );
  }

  @override
  void didUpdateWidget(ViewerFilmstrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The viewer echoes our own selections while the finger is still moving.
    // Only an external page change should move the strip back into position.
    if (widget.currentIndex != _selectedIndex ||
        widget.assets.length != oldWidget.assets.length) {
      _selectedIndex = widget.currentIndex;
      _scrubbing = false;
      _scheduleCenter();
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scheduleCenter() {
    if (_centerScheduled) return;
    _centerScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _centerScheduled = false;
      if (!mounted || _scrubbing || !_scrollController.hasClients) return;
      final position = _scrollController.position;
      final target = (_selectedIndex * _itemExtent).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      );
      final distance = (target - position.pixels).abs();
      if (distance < 0.5) return;
      if (distance > position.viewportDimension ||
          MediaQuery.disableAnimationsOf(context)) {
        _scrollController.jumpTo(target);
      } else {
        _scrollController.animateTo(
          target,
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
        );
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _select(int index, {required bool haptic}) {
    if (index == _selectedIndex) return;
    _selectedIndex = index;
    if (haptic) HapticFeedback.selectionClick();
    widget.onIndexSelected(index);
  }

  bool _onScroll(ScrollNotification event) {
    if (event.depth != 0) return false;
    if (event is ScrollStartNotification && event.dragDetails != null) {
      _scrubbing = true;
    } else if (event is ScrollUpdateNotification) {
      if (event.dragDetails != null) _scrubbing = true;
      if (_scrubbing) {
        final index = (event.metrics.pixels / _itemExtent).round();
        _select(
          index.clamp(0, widget.assets.length - 1),
          haptic: event.dragDetails != null,
        );
      }
    } else if (event is ScrollEndNotification && _scrubbing) {
      _scrubbing = false;
      _scheduleCenter();
    }
    return false;
  }

  Widget _buildThumbnail(BuildContext context, int index) {
    final l10n = AppLocalizations.of(context)!;
    final asset = widget.assets[index];
    final isCurrent = index == widget.currentIndex;
    final type = switch (asset.type) {
      MediaType.image => l10n.infoTypePhoto,
      MediaType.livePhoto => l10n.infoTypeLivePhoto,
      MediaType.video => l10n.infoTypeVideo,
      MediaType.audio => '',
    };
    void select() {
      _scrubbing = false;
      _select(index, haptic: true);
      _scheduleCenter();
    }

    return Semantics(
      button: true,
      selected: isCurrent,
      label: type,
      value: '${index + 1} / ${widget.assets.length}',
      onTap: select,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: select,
        child: Center(
          child: AnimatedContainer(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 120),
            curve: Curves.easeOut,
            width: 46,
            height: isCurrent ? 50 : 42,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: isCurrent ? Colors.white : Colors.transparent,
                width: 2,
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: _FilmstripThumb(
                repository: widget.repository,
                assetId: asset.id,
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.assets.length < 2) return const SizedBox.shrink();
    return SizedBox(
      height: 58,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final inset = ((constraints.maxWidth - _itemExtent) / 2).clamp(
            0.0,
            double.infinity,
          );
          return NotificationListener<ScrollNotification>(
            onNotification: _onScroll,
            child: ListView.builder(
              controller: _scrollController,
              scrollDirection: Axis.horizontal,
              itemExtent: _itemExtent,
              addAutomaticKeepAlives: false,
              scrollCacheExtent: const ScrollCacheExtent.pixels(_itemExtent),
              padding: EdgeInsets.symmetric(horizontal: inset),
              itemCount: widget.assets.length,
              itemBuilder: _buildThumbnail,
            ),
          );
        },
      ),
    );
  }
}

class _FilmstripThumb extends StatefulWidget {
  const _FilmstripThumb({required this.repository, required this.assetId});

  final MediaRepository repository;
  final String assetId;

  @override
  State<_FilmstripThumb> createState() => _FilmstripThumbState();
}

class _FilmstripThumbState extends State<_FilmstripThumb> {
  static int _sequence = 0;
  late String _requestId;
  late Future<Uint8List?> _thumbnail;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(_FilmstripThumb oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.assetId != widget.assetId ||
        !identical(oldWidget.repository, widget.repository)) {
      _cancel(oldWidget.repository);
      _load();
    }
  }

  void _load() {
    _requestId = 'filmstrip-${++_sequence}';
    _thumbnail = widget.repository.loadThumbnail(
      widget.assetId,
      size: 120,
      requestId: _requestId,
    );
  }

  void _cancel(MediaRepository repository) {
    unawaited(
      repository.cancelThumbnailRequest(_requestId).catchError((Object _) {}),
    );
  }

  @override
  void dispose() {
    _cancel(widget.repository);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List?>(
    key: ValueKey(_requestId),
    future: _thumbnail,
    builder: (context, snapshot) {
      final bytes = snapshot.data;
      if (bytes == null || bytes.isEmpty) {
        return const ColoredBox(color: Colors.white12);
      }
      return Image.memory(
        bytes,
        fit: BoxFit.cover,
        filterQuality: FilterQuality.low,
      );
    },
  );
}
