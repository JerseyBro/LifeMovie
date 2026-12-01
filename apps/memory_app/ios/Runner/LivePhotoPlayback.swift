import Flutter
import Photos
import PhotosUI
import UIKit

/// Created only while the current Live Photo is held. Flutter owns all touches.
final class LivePhotoPlaybackFactory: NSObject, FlutterPlatformViewFactory {
  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    FlutterStandardMessageCodec.sharedInstance()
  }

  func create(withFrame frame: CGRect, viewIdentifier viewId: Int64, arguments args: Any?) -> FlutterPlatformView {
    let options = args as? [String: String]
    let assetID = options?["assetId"] ?? ""
    return LivePhotoPlayback(frame: frame, unavailable: options?["unavailable"] ?? "") { size, completion in
      let manager = PHImageManager.default()
      guard let asset = PHAsset.fetchAssets(withLocalIdentifiers: [assetID], options: nil).firstObject,
            asset.mediaSubtypes.contains(.photoLive) else {
        completion(nil)
        return {}
      }
      let options = PHLivePhotoRequestOptions()
      options.deliveryMode = .highQualityFormat
      options.isNetworkAccessAllowed = true
      let id = manager.requestLivePhoto(for: asset, targetSize: size, contentMode: .aspectFit, options: options) { photo, info in
        guard (info?[PHImageResultIsDegradedKey] as? Bool) != true else { return }
        completion(photo)
      }
      return { manager.cancelImageRequest(id) }
    }
  }
}

final class LivePhotoPlayback: UIView, FlutterPlatformView {
  typealias Load = (CGSize, @escaping (PHLivePhoto?) -> Void) -> () -> Void
  private let load: Load
  private let player = PHLivePhotoView()
  private let message = UILabel()
  private let spinner = UIActivityIndicatorView(style: .medium)
  private var cancel: (() -> Void)?
  private var generation = 0
  private var started = false

  init(frame: CGRect, unavailable: String, load: @escaping Load) {
    self.load = load
    super.init(frame: frame)
    isUserInteractionEnabled = false
    backgroundColor = .clear
    isOpaque = false
    player.isHidden = true
    player.contentMode = .scaleAspectFit
    player.playbackGestureRecognizer.isEnabled = false
    player.frame = bounds
    player.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    addSubview(player)
    message.text = unavailable
    message.textColor = .white
    message.backgroundColor = UIColor.black.withAlphaComponent(0.7)
    message.numberOfLines = 0
    message.textAlignment = .center
    message.font = .preferredFont(forTextStyle: .callout)
    message.isHidden = true
    spinner.color = .white
    for view in [message, spinner] {
      view.translatesAutoresizingMaskIntoConstraints = false
      addSubview(view)
      NSLayoutConstraint.activate([
        view.centerXAnchor.constraint(equalTo: centerXAnchor),
        view.centerYAnchor.constraint(equalTo: centerYAnchor),
        view.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor)
      ])
    }
    NotificationCenter.default.addObserver(self, selector: #selector(stop),
      name: UIApplication.willResignActiveNotification, object: nil)
  }

  required init?(coder: NSCoder) { nil }
  func view() -> UIView { self }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    if window == nil {
      stop()
      started = false
    } else {
      setNeedsLayout()
    }
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    guard let window, !started, bounds.width > 0, bounds.height > 0,
          UIApplication.shared.applicationState == .active else { return }
    started = true
    message.isHidden = true
    spinner.startAnimating()
    let pixelScale = min(window.screen.scale, 2200 / max(bounds.width, bounds.height))
    let target = CGSize(width: bounds.width * pixelScale, height: bounds.height * pixelScale)
    let ticket = generation
    cancel = load(target) { [weak self] photo in
      DispatchQueue.main.async {
        guard let self, self.window != nil, self.generation == ticket else { return }
        self.spinner.stopAnimating()
        guard let photo else {
          self.message.isHidden = false
          return
        }
        self.player.livePhoto = photo
        self.player.isHidden = false
        self.player.startPlayback(with: .full)
      }
    }
  }

  @objc private func stop() {
    generation += 1
    cancel?()
    cancel = nil
    spinner.stopAnimating()
    message.isHidden = true
    player.stopPlayback()
    player.isHidden = true
    player.livePhoto = nil
  }
}
