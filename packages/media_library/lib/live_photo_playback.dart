import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:memory_domain/memory_domain.dart';

import 'media_repository.dart';

/// A display-only PhotoKit surface. The viewer owns the long press, and
/// removing the surface ends the native request and playback.
WidgetBuilder? livePhotoPlaybackFor(
  MediaRepository repository,
  MediaAsset asset, {
  required String unavailable,
}) {
  if (kIsWeb ||
      defaultTargetPlatform != TargetPlatform.iOS ||
      repository is! PhotoKitMediaRepository ||
      asset.type != MediaType.livePhoto) {
    return null;
  }
  return (_) => UiKitView(
    viewType: 'com.lifemovie/live_photo',
    creationParams: {
      'assetId': asset.localIdentifier ?? asset.id,
      'unavailable': unavailable,
    },
    creationParamsCodec: const StandardMessageCodec(),
    hitTestBehavior: PlatformViewHitTestBehavior.transparent,
  );
}
