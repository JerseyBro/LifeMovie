import 'dart:io';

import 'package:flutter/material.dart';
import 'package:media_library/media_library.dart';
import 'package:memory_app/l10n/app_localizations.dart';
import 'package:memory_app/media_viewer/viewer_photo_gestures.dart';
import 'package:memory_app/widgets/media_preview.dart';
import 'package:memory_domain/memory_domain.dart';
import 'package:video_player/video_player.dart';

/// Minimal video capability inside the viewer: poster first, then
/// play/pause, scrub and mute. No trimming, no filters, no editor.
class ViewerVideoPage extends StatefulWidget {
  const ViewerVideoPage({
    super.key,
    required this.repository,
    required this.asset,
    required this.isActive,
    required this.onTap,
    required this.onDoubleTap,
    required this.onDismissUpdate,
    required this.onDismissEnd,
    this.onDismissCancel,
    this.showControls = true,
    this.createController = _createController,
  });

  final MediaRepository repository;
  final MediaAsset asset;
  final bool isActive;
  final VoidCallback onTap;
  final VoidCallback onDoubleTap;
  final ValueChanged<double> onDismissUpdate;
  final ValueChanged<double> onDismissEnd;
  final VoidCallback? onDismissCancel;
  final bool showControls;
  final VideoPlayerController Function(Uri uri) createController;

  @override
  State<ViewerVideoPage> createState() => _ViewerVideoPageState();
}

VideoPlayerController _createController(Uri uri) =>
    uri.scheme == 'file' || uri.scheme.isEmpty
    ? VideoPlayerController.file(File.fromUri(uri))
    : VideoPlayerController.networkUrl(uri);

class _ViewerVideoPageState extends State<ViewerVideoPage> {
  VideoPlayerController? _controller;
  int _revision = 0;
  bool _loading = false;
  bool _loadFailed = false;

  @override
  void initState() {
    super.initState();
    if (widget.isActive) _preparePlayback();
  }

  Future<void> _preparePlayback() async {
    if (!widget.isActive || _loading || _controller != null) return;
    final revision = ++_revision;
    _loading = true;
    _loadFailed = false;
    try {
      final url = await widget.repository.loadVideoPlaybackUrl(widget.asset.id);
      if (!mounted || revision != _revision) return;
      if (url == null || url.trim().isEmpty) {
        _unavailable();
        return;
      }
      final controller = widget.createController(Uri.parse(url));
      _controller = controller;
      await controller.initialize();
      if (!mounted || revision != _revision) return;
      if (!controller.value.isInitialized || controller.value.hasError) {
        _unavailable();
        return;
      }
      controller.addListener(_onPlaybackTick);
      setState(() => _loading = false);
    } on Object {
      if (mounted && revision == _revision) _unavailable();
    }
  }

  void _releaseController() {
    final controller = _controller;
    _controller = null;
    if (controller == null) return;
    controller.removeListener(_onPlaybackTick);
    // An error can be reported from a player listener; release it after the
    // current notification stack unwinds.
    Future<void>.microtask(controller.dispose).ignore();
  }

  void _unavailable() {
    _releaseController();
    setState(() {
      _loading = false;
      _loadFailed = true;
    });
  }

  Future<void> _perform(
    VideoPlayerController controller,
    Future<void> Function() command,
  ) async {
    if (!widget.isActive || !identical(controller, _controller)) return;
    try {
      await command();
    } on Object {
      if (mounted && identical(controller, _controller)) _unavailable();
    }
  }

  void _onPlaybackTick() {
    final controller = _controller;
    if (controller == null || !mounted) return;
    if (controller.value.hasError) {
      _unavailable();
      return;
    }
    setState(() {});
  }

  @override
  void didUpdateWidget(ViewerVideoPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive != oldWidget.isActive ||
        widget.asset.id != oldWidget.asset.id ||
        !identical(widget.repository, oldWidget.repository)) {
      _revision++;
      _releaseController();
      _loading = false;
      _loadFailed = false;
      if (widget.isActive) _preparePlayback();
    }
  }

  @override
  void dispose() {
    _revision++;
    _releaseController();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final l10n = AppLocalizations.of(context)!;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (!_loading && controller != null && controller.value.isInitialized)
          Center(
            child: AspectRatio(
              aspectRatio: controller.value.aspectRatio,
              child: VideoPlayer(controller),
            ),
          )
        else
          MediaPreview(
            repository: widget.repository,
            assetId: widget.asset.id,
            size: detailPreviewSize,
            fit: BoxFit.contain,
            borderRadius: 0,
          ),
        // Playback controls and retry own their touches. Only the rest of the
        // video surface participates in chrome / dismiss gestures.
        RawGestureDetector(
          behavior: HitTestBehavior.opaque,
          gestures: <Type, GestureRecognizerFactory>{
            TapSequenceRecognizer:
                GestureRecognizerFactoryWithHandlers<TapSequenceRecognizer>(
                  () => TapSequenceRecognizer(
                    onTap: () => widget.onTap(),
                    onDoubleTap: (_) => widget.onDoubleTap(),
                  ),
                  (instance) {},
                ),
            ViewerVerticalDragRecognizer:
                GestureRecognizerFactoryWithHandlers<
                  ViewerVerticalDragRecognizer
                >(() => ViewerVerticalDragRecognizer(), (instance) {
                  instance
                    ..onStart = (_) {}
                    ..onUpdate = (details) {
                      widget.onDismissUpdate(details.primaryDelta ?? 0);
                    }
                    ..onEnd = (details) {
                      widget.onDismissEnd(details.primaryVelocity ?? 0);
                    }
                    ..onCancel = widget.onDismissCancel;
                }),
          },
        ),
        if (widget.showControls &&
            !_loading &&
            controller != null &&
            controller.value.isInitialized)
          _VideoControls(
            controller: controller,
            perform: (command) => _perform(controller, command),
            labels: (
              play: l10n.viewerVideoPlay,
              pause: l10n.viewerVideoPause,
              mute: l10n.viewerVideoMute,
              unmute: l10n.viewerVideoUnmute,
            ),
          )
        else if (_loadFailed)
          Center(
            child: Material(
              color: Colors.black87,
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      l10n.viewerVideoUnavailable,
                      style: const TextStyle(color: Colors.white),
                    ),
                    TextButton(
                      onPressed: () => setState(() {
                        _preparePlayback();
                      }),
                      child: Text(
                        l10n.viewerRetry,
                        style: const TextStyle(color: Colors.white),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _VideoControls extends StatelessWidget {
  const _VideoControls({
    required this.controller,
    required this.perform,
    required this.labels,
  });

  final VideoPlayerController controller;
  final void Function(Future<void> Function()) perform;
  final ({String play, String pause, String mute, String unmute}) labels;

  @override
  Widget build(BuildContext context) {
    final value = controller.value;
    final position = value.position;
    final duration = value.duration;
    final playing = value.isPlaying;
    final muted = value.volume == 0;
    return Align(
      alignment: const Alignment(0, .4),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        child: Row(
          children: [
            IconButton(
              tooltip: playing ? labels.pause : labels.play,
              icon: Icon(
                playing
                    ? Icons.pause_circle_outline
                    : Icons.play_circle_outline,
                color: Colors.white,
                size: 36,
              ),
              onPressed: () =>
                  perform(playing ? controller.pause : controller.play),
            ),
            Text(
              _label(position),
              style: const TextStyle(color: Colors.white70, fontSize: 12),
            ),
            Expanded(
              child: SliderTheme(
                data: const SliderThemeData(
                  trackHeight: 2,
                  thumbShape: RoundSliderThumbShape(enabledThumbRadius: 6),
                ),
                child: Slider(
                  value: position.inMilliseconds
                      .clamp(0, duration.inMilliseconds)
                      .toDouble(),
                  max: duration.inMilliseconds.toDouble(),
                  onChanged: (value) {
                    perform(
                      () => controller.seekTo(
                        Duration(milliseconds: value.round()),
                      ),
                    );
                  },
                ),
              ),
            ),
            Text(
              _label(duration),
              style: const TextStyle(color: Colors.white70, fontSize: 12),
            ),
            IconButton(
              tooltip: muted ? labels.unmute : labels.mute,
              icon: Icon(
                muted ? Icons.volume_off : Icons.volume_up,
                color: Colors.white,
              ),
              onPressed: () =>
                  perform(() => controller.setVolume(muted ? 1 : 0)),
            ),
          ],
        ),
      ),
    );
  }

  String _label(Duration duration) {
    final minutes = duration.inMinutes;
    final seconds = duration.inSeconds % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }
}
