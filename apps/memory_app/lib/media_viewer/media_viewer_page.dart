import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:media_library/media_library.dart';
import 'package:memory_app/l10n/app_localizations.dart';
import 'package:memory_app/media_editor/edit_recipe_store.dart';
import 'package:memory_app/media_editor/media_editor_page.dart';
import 'package:memory_app/media_viewer/photo_open_transition.dart';
import 'package:memory_app/media_viewer/viewer_bottom_bar.dart';
import 'package:memory_app/media_viewer/viewer_filmstrip.dart';
import 'package:memory_app/media_viewer/viewer_gesture_policy.dart';
import 'package:memory_app/media_viewer/viewer_info_sheet.dart';
import 'package:memory_app/media_viewer/viewer_media_loader.dart';
import 'package:memory_app/media_viewer/viewer_photo_view.dart';
import 'package:memory_app/media_viewer/viewer_top_bar.dart';
import 'package:memory_app/media_viewer/viewer_video_page.dart';
import 'package:memory_domain/memory_domain.dart';

/// Fullscreen media viewer V3 (ADR_MEDIA_VIEWER_ARCHITECTURE).
///
/// Gesture ownership is exclusive per touch sequence:
///   horizontal -> PageView paging
///   vertical   -> interactive dismiss (photo follows finger, background dims)
///   pinch/double-tap -> zoom (zoomed photo owns everything until back to 1x)
class MediaViewerPage extends StatefulWidget {
  const MediaViewerPage({
    super.key,
    required this.repository,
    required this.assets,
    required this.initialIndex,
    this.initialSourceRect,
    this.initialThumb,
    this.memoryScopeLabel,
    this.editStore,
  });

  final MediaRepository repository;
  final List<MediaAsset> assets;
  final int initialIndex;
  final Rect? initialSourceRect;
  final Uint8List? initialThumb;
  final String? memoryScopeLabel;
  final EditRecipeStore? editStore;

  @override
  State<MediaViewerPage> createState() => _MediaViewerPageState();
}

class _MediaViewerPageState extends State<MediaViewerPage>
    with SingleTickerProviderStateMixin {
  static const Duration _dismissDuration = Duration(milliseconds: 200);

  late final ViewerMediaLoader _loader;
  late final PageController _pageController;
  late final int _openingIndex;
  late int _currentIndex;
  final ViewerGesturePolicy _policy = const ViewerGesturePolicy();

  bool _chromeVisible = true;
  bool _zoomed = false;
  double _verticalDirection = 0;
  bool? _chromeBeforeTap;
  bool _dismissing = false;
  late final AnimationController _dismissMotion;

  // Non-destructive edits: recipes per asset id, favorites per asset id.
  late final EditRecipeStore _editStore =
      widget.editStore ?? EditRecipeStore.inMemory();
  final Map<String, EditRecipe> _recipes = {};
  final Map<String, bool> _favorites = {};
  final Set<String> _pendingFavorites = {};

  @override
  void initState() {
    super.initState();
    _dismissMotion = AnimationController.unbounded(vsync: this)
      ..addListener(() => setState(() {}));
    final index = widget.assets.isEmpty
        ? 0
        : widget.initialIndex.clamp(0, widget.assets.length - 1);
    _openingIndex = index;
    _currentIndex = index;
    _pageController = PageController(initialPage: index);
    _loader = ViewerMediaLoader(
      repository: widget.repository,
      assets: widget.assets,
    );
    _loader.focus(index);
    _loadRecipe(index);
  }

  Future<void> _loadRecipe(int index) async {
    if (index < 0 || index >= widget.assets.length) return;
    final asset = widget.assets[index];
    if (asset.type == MediaType.video || asset.type == MediaType.audio) return;
    final recipe = await _editStore.load(asset.id);
    if (!mounted) return;
    setState(() {
      if (recipe == null) {
        _recipes.remove(asset.id);
      } else {
        _recipes[asset.id] = recipe;
      }
    });
    if (index == _currentIndex) _syncReturnAppearance();
  }

  void _syncReturnAppearance() {
    final edited =
        _recipes[widget.assets[_currentIndex].id]?.isIdentity == false;
    PhotoViewerRoute.of(context)?.setPhotoTransformed(_zoomed || edited);
  }

  @override
  void dispose() {
    _dismissMotion.dispose();
    _pageController.dispose();
    _loader.dispose();
    super.dispose();
  }

  bool get _interactive => !_dismissing;

  // --- Chrome ---------------------------------------------------------------

  void _handleTap() {
    if (!_interactive) return;
    _chromeBeforeTap = _chromeVisible;
    setState(() => _chromeVisible = !_chromeVisible);
  }

  void _handleDoubleTap() {
    final before = _chromeBeforeTap;
    _chromeBeforeTap = null;
    if (_interactive && before != null) setState(() => _chromeVisible = before);
  }

  void _onPageChanged(int index) {
    _dismissMotion.value = 0;
    setState(() {
      _currentIndex = index;
      _zoomed = false;
      _verticalDirection = 0;
      _chromeBeforeTap = null;
    });
    PhotoViewerRoute.of(context)?.showAsset(widget.assets[index].id);
    _syncReturnAppearance();
    _loader.focus(index);
    _loadRecipe(index);
  }

  void _jumpTo(int index) {
    if (index != _currentIndex && _interactive) {
      _pageController.jumpToPage(index);
    }
  }

  double get _dismissProgress =>
      (_dismissMotion.value / (MediaQuery.sizeOf(context).height * .6)).clamp(
        0.0,
        1.0,
      );

  double get _photoScale => MediaQuery.disableAnimationsOf(context)
      ? 1.0
      : 1.0 - .18 * _dismissProgress;

  void _onVerticalUpdate(double delta) {
    if (!_interactive || _zoomed || delta == 0) return;
    if (_verticalDirection == 0) {
      _dismissMotion.stop();
      _verticalDirection = delta.sign;
      if (_dismissMotion.value.sign != _verticalDirection) {
        _dismissMotion.value = 0;
      }
    }
    // A reversal retraces this drag. A single touch cannot switch from
    // inspecting the photo to leaving it.
    final next = _dismissMotion.value + delta;
    _dismissMotion.value = next.sign == _verticalDirection ? next : 0;
  }

  void _onVerticalEnd(double velocity) {
    if (!_interactive || _verticalDirection == 0) return;
    final direction = _verticalDirection;
    _verticalDirection = 0;
    final distance = _dismissMotion.value;
    if (direction > 0 &&
        _policy.shouldCompleteDismiss(distance: distance, velocity: velocity)) {
      _dismissing = true;
      PhotoViewerRoute.of(context)?.finishDrag(
        offsetY: distance,
        scale: _photoScale,
        backgroundOpacity: 1 - _dismissProgress * .9,
      );
      Navigator.of(context).pop();
      return;
    }
    if (direction < 0 &&
        _policy.shouldOpenInfo(distance: distance, velocity: velocity)) {
      _showInfo();
    }
    _returnToRest();
  }

  void _onVerticalCancel() {
    if (_verticalDirection == 0 || !_interactive) return;
    _verticalDirection = 0;
    _returnToRest();
  }

  void _returnToRest() {
    if (_dismissMotion.value == 0) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _dismissMotion.value = 0;
    } else {
      _dismissMotion.animateTo(
        0,
        duration: _dismissDuration,
        curve: Curves.easeOutCubic,
      );
    }
  }

  // --- Bottom actions ------------------------------------------------------------

  Future<void> _toggleFavorite() async {
    final asset = widget.assets[_currentIndex];
    if (!_pendingFavorites.add(asset.id)) return;
    final next = !(_favorites[asset.id] ?? asset.isFavorite);
    setState(() => _favorites[asset.id] = next);
    var saved = false;
    try {
      saved = await widget.repository.setFavorite(asset.id, favorite: next);
    } on Exception {
      // Permission may have changed while the system was handling the action.
    } finally {
      if (mounted) {
        setState(() {
          _pendingFavorites.remove(asset.id);
          if (!saved) _favorites[asset.id] = !next;
        });
      }
    }
  }

  Future<void> _shareCurrent() async {
    await widget.repository.presentShareSheet(widget.assets[_currentIndex].id);
  }

  void _showInfo() {
    if (ModalRoute.of(context)?.isCurrent == false) return;
    showViewerInfoSheet(
      context,
      asset: widget.assets[_currentIndex],
      repository: widget.repository,
      memoryScopeLabel: widget.memoryScopeLabel,
    );
  }

  Future<void> _openEditor() async {
    final asset = widget.assets[_currentIndex];
    if (asset.type == MediaType.video || asset.type == MediaType.audio) return;
    final recipe = await _editStore.load(asset.id);
    if (!mounted || widget.assets[_currentIndex].id != asset.id) return;
    await Navigator.of(context).push(
      MaterialPageRoute<EditRecipe>(
        builder: (_) => MediaEditorPage(
          repository: widget.repository,
          asset: asset,
          store: _editStore,
          initialRecipe: recipe,
        ),
      ),
    );
    if (mounted) await _loadRecipe(_currentIndex);
  }

  // --- Build ---------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    if (widget.assets.isEmpty) {
      return const Scaffold(backgroundColor: Colors.black);
    }
    final progress = _dismissProgress;
    final offset = _dismissMotion.value;
    return Scaffold(
      backgroundColor: Colors.black.withValues(alpha: 1 - progress * .9),
      body: Stack(
        children: [
          // Photo layer: follows the dismiss finger, dims the background.
          Transform.translate(
            offset: Offset(
              0,
              offset >= 0 ? offset : (offset * .2).clamp(-48.0, 0.0),
            ),
            child: Transform.scale(
              scale: _photoScale,
              child: PageView.builder(
                controller: _pageController,
                physics: const PageScrollPhysics(),
                itemCount: widget.assets.length,
                onPageChanged: _onPageChanged,
                itemBuilder: (context, index) {
                  final asset = widget.assets[index];
                  if (asset.type == MediaType.video ||
                      asset.type == MediaType.audio) {
                    return ViewerVideoPage(
                      key: ValueKey('video-$index'),
                      repository: widget.repository,
                      asset: asset,
                      isActive: index == _currentIndex,
                      showControls: _chromeVisible,
                      onTap: _handleTap,
                      onDoubleTap: _handleDoubleTap,
                      onDismissUpdate: _onVerticalUpdate,
                      onDismissEnd: _onVerticalEnd,
                      onDismissCancel: _onVerticalCancel,
                    );
                  }
                  return ViewerPhotoView(
                    key: ValueKey('photo-$index'),
                    loader: _loader,
                    index: index,
                    asset: asset,
                    isActive: index == _currentIndex,
                    initialThumb: index == _openingIndex
                        ? widget.initialThumb
                        : null,
                    recipe: _recipes[asset.id],
                    livePlaybackBuilder: _recipes[asset.id]?.isIdentity == false
                        ? null
                        : livePhotoPlaybackFor(
                            widget.repository,
                            asset,
                            unavailable: AppLocalizations.of(
                              context,
                            )!.livePhotoUnavailable,
                          ),
                    onZoomChanged: (zoomed) {
                      if (index != _currentIndex) return;
                      _zoomed = zoomed;
                      _syncReturnAppearance();
                    },
                    onDismissUpdate: _onVerticalUpdate,
                    onDismissEnd: _onVerticalEnd,
                    onDismissCancel: _onVerticalCancel,
                    onTap: _handleTap,
                    onDoubleTap: _handleDoubleTap,
                  );
                },
              ),
            ),
          ),
          // Chrome layer fades with dismiss progress and chrome visibility.
          IgnorePointer(
            ignoring: !_chromeVisible,
            child: AnimatedOpacity(
              opacity: _chromeVisible ? 1 - progress : 0,
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOut,
              child: Column(
                children: [
                  ViewerTopBar(
                    currentIndex: _currentIndex,
                    total: widget.assets.length,
                    onClose: () => Navigator.of(context).pop(),
                  ),
                  const Spacer(),
                  SafeArea(
                    top: false,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ViewerBottomBar(
                          asset: widget.assets[_currentIndex],
                          isFavorite:
                              _favorites[widget.assets[_currentIndex].id] ??
                              widget.assets[_currentIndex].isFavorite,
                          onToggleFavorite:
                              _pendingFavorites.contains(
                                widget.assets[_currentIndex].id,
                              )
                              ? null
                              : _toggleFavorite,
                          onShare: _shareCurrent,
                          onInfo: _showInfo,
                          onEdit: _openEditor,
                        ),
                        ViewerFilmstrip(
                          repository: widget.repository,
                          assets: widget.assets,
                          currentIndex: _currentIndex,
                          onIndexSelected: _jumpTo,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
