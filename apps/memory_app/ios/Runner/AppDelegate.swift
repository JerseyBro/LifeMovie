import AVFoundation
import CoreLocation
import Flutter
import Photos
import PhotosUI
import UIKit

/// The iOS 14 PhotosUI method can present asynchronously and has no dismissal callback.
/// UIKit may dismiss the sheet interactively or programmatically. Observe both through
/// the presenter's modal state without replacing PhotosUI's presentation delegate.
@MainActor
func waitForLegacyPickerDismissal(
  presentationDeadline: DispatchTime = .now() + 5,
  isPresented: @escaping () -> Bool,
  completion: @escaping (Bool) -> Void
) {
  var didPresent = false
  func checkPresentation() {
    if isPresented() {
      didPresent = true
    } else if didPresent {
      completion(true)
      return
    } else if DispatchTime.now() >= presentationDeadline {
      completion(false)
      return
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(100)) { checkPresentation() }
  }
  checkPresentation()
}

/// PhotoKit can deliver multiple callbacks, on arbitrary queues. Tickets keep
/// cancellation and delivery tied to the original invocation even if an ID is reused.
@MainActor
final class PhotoImageRequests {
  final class Ticket {
    fileprivate let key: String?
    fileprivate var result: FlutterResult?
    fileprivate var receivedFinal = false
    var nativeID: PHImageRequestID?
    var encoding: DispatchWorkItem?

    fileprivate init(key: String?, result: @escaping FlutterResult) {
      self.key = key
      self.result = result
    }
  }

  private let cancelNative: (PHImageRequestID) -> Void
  private var named: [String: Ticket] = [:]

  init(cancelNative: @escaping (PHImageRequestID) -> Void) {
    self.cancelNative = cancelNative
  }

  func begin(_ key: String?, result: @escaping FlutterResult) -> Ticket {
    cancel(key)
    let ticket = Ticket(key: key, result: result)
    if let key { named[key] = ticket }
    return ticket
  }

  func claimFinal(_ ticket: Ticket) -> Bool {
    guard ticket.result != nil, !ticket.receivedFinal else { return false }
    ticket.receivedFinal = true
    return true
  }

  func finish(_ ticket: Ticket, with value: Any?) {
    guard let result = ticket.result else { return }
    ticket.result = nil
    ticket.encoding = nil
    if let key = ticket.key, named[key] === ticket { named.removeValue(forKey: key) }
    result(value)
  }

  func cancel(_ key: String?) {
    guard let key, let ticket = named[key] else { return }
    ticket.encoding?.cancel()
    if let nativeID = ticket.nativeID { cancelNative(nativeID) }
    finish(ticket, with: nil)
  }
}

@main
@objc class AppDelegate: FlutterAppDelegate {
  private let imageManager = PHCachingImageManager()
  private lazy var photoRequests = PhotoImageRequests(cancelNative: imageManager.cancelImageRequest)
  private let imageEncodingQueue = DispatchQueue(label: "com.lifemovie.image-encoding", qos: .userInitiated)

  private let formatter = ISO8601DateFormatter()
  private let geocoder = CLGeocoder()
  private var placeLabelCache: [String: String] = [:]

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)
    registrar(forPlugin: "LifeMovieLivePhotoPlayback")?.register(
      LivePhotoPlaybackFactory(), withId: "com.lifemovie/live_photo")
    let controller = window?.rootViewController as! FlutterViewController
    let channel = FlutterMethodChannel(name: "com.lifemovie/media_library", binaryMessenger: controller.binaryMessenger)
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "getPermissionStatus": result(self.photoPermissionStatus())
      case "requestPermission":
        PHPhotoLibrary.requestAuthorization(for: .readWrite) { _ in DispatchQueue.main.async { result(self.photoPermissionStatus()) } }
      case "fetchAssets":
        let args = call.arguments as? [String: Any]
        result(self.fetchAssets(offset: args?["offset"] as? Int ?? 0, limit: args?["limit"] as? Int ?? 200, filter: args?["filter"] as? String ?? "all"))
      case "fetchAssetsByDateRange":
        let args = call.arguments as? [String: Any]
        result(self.fetchAssetsByDateRange(start: args?["start"] as? String, end: args?["end"] as? String, filter: args?["filter"] as? String ?? "all", offset: args?["offset"] as? Int ?? 0, limit: args?["limit"] as? Int ?? 500))
      case "loadThumbnail":
        let args = call.arguments as? [String: Any]
        self.loadThumbnail(id: args?["id"] as? String, size: args?["size"] as? Int ?? 320, requestId: args?["requestId"] as? String, result: result)
      case "loadPreview":
        let args = call.arguments as? [String: Any]
        self.loadPreview(id: args?["id"] as? String, maxPixelSize: args?["maxPixelSize"] as? Int, requestId: args?["requestId"] as? String, result: result)
      case "cancelThumbnailRequest":
        let args = call.arguments as? [String: Any]
        self.photoRequests.cancel(args?["requestId"] as? String)
        result(nil)
      case "presentLimitedLibraryPicker":
        self.presentLimitedLibraryPicker(from: controller, result: result)
      case "setFavorite":
        let args = call.arguments as? [String: Any]
        self.setFavorite(id: args?["id"] as? String, favorite: args?["favorite"] as? Bool ?? false, result: result)
      case "presentShareSheet":
        let args = call.arguments as? [String: Any]
        self.presentShareSheet(id: args?["id"] as? String, result: result)
      case "loadVideoPlaybackUrl":
        let args = call.arguments as? [String: Any]
        self.loadVideoPlaybackUrl(id: args?["id"] as? String, result: result)
      case "loadPlaceLabel":
        let args = call.arguments as? [String: Any]
        let latitude = args?["latitude"] as? Double ?? 0
        let longitude = args?["longitude"] as? Double ?? 0
        self.loadPlaceLabel(latitude: latitude, longitude: longitude, result: result)
      default: result(FlutterMethodNotImplemented)
      }
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  private func photoPermissionStatus() -> String {
    switch PHPhotoLibrary.authorizationStatus(for: .readWrite) {
    case .authorized: return "authorized"
    case .limited: return "limited"
    case .denied: return "denied"
    case .restricted: return "restricted"
    case .notDetermined: return "notDetermined"
    @unknown default: return "notDetermined"
    }
  }

  private func presentLimitedLibraryPicker(from controller: UIViewController, result: @escaping FlutterResult) {
    guard PHPhotoLibrary.authorizationStatus(for: .readWrite) == .limited else {
      // PhotosUI does nothing (including not calling its completion) outside limited access.
      result(photoPermissionStatus())
      return
    }
    guard controller.viewIfLoaded?.window != nil, controller.presentedViewController == nil else {
      result(FlutterError(code: "picker_unavailable", message: "Cannot present the photo picker", details: nil))
      return
    }
    let library = PHPhotoLibrary.shared()
    if #available(iOS 15, *) {
      library.presentLimitedLibraryPicker(from: controller) { _ in
        DispatchQueue.main.async { result(self.photoPermissionStatus()) }
      }
    } else {
      library.presentLimitedLibraryPicker(from: controller)
      // A library-change notification alone misses Cancel and unchanged selections.
      waitForLegacyPickerDismissal(isPresented: {
        controller.presentedViewController != nil || controller.transitionCoordinator != nil
      }) { dismissed in
        if dismissed {
          result(self.photoPermissionStatus())
        } else {
          result(FlutterError(code: "picker_unavailable", message: "Photo picker did not appear", details: nil))
        }
      }
    }
  }

  private func fetchAssets(offset: Int, limit: Int, filter: String) -> [[String: Any]] {
    let options = PHFetchOptions()
    options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: true)]
    options.predicate = mediaPredicate(filter: filter)
    let assets = PHAsset.fetchAssets(with: options)
    let start = min(max(offset, 0), assets.count)
    let end = min(start + max(limit, 1), assets.count)
    var output: [[String: Any]] = []
    for index in start..<end {
      let asset = assets.object(at: index)
      output.append(assetPayload(asset))
    }
    return output
  }

  private func fetchAssetsByDateRange(start: String?, end: String?, filter: String, offset: Int, limit: Int) -> [[String: Any]] {
    guard let start, let end, let startDate = formatter.date(from: start), let endDate = formatter.date(from: end) else {
      return []
    }
    let options = PHFetchOptions()
    options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: true)]
    let datePredicate = NSPredicate(format: "creationDate >= %@ AND creationDate <= %@", startDate as NSDate, endDate as NSDate)
    if let media = mediaPredicate(filter: filter) {
      options.predicate = NSCompoundPredicate(andPredicateWithSubpredicates: [datePredicate, media])
    } else {
      options.predicate = datePredicate
    }
    var output: [[String: Any]] = []
    let assets = PHAsset.fetchAssets(with: options)
    let startIndex = min(max(offset, 0), assets.count)
    let endIndex = min(startIndex + max(limit, 1), assets.count)
    for index in startIndex..<endIndex {
      output.append(assetPayload(assets.object(at: index)))
    }
    return output
  }

  private func loadThumbnail(id: String?, size: Int, requestId: String?, result: @escaping FlutterResult) {
    loadImage(id: id, size: size, thumbnail: true, requestId: requestId, result: result)
  }

  private func loadPreview(id: String?, maxPixelSize: Int?, requestId: String?, result: @escaping FlutterResult) {
    let size = maxPixelSize ?? Int(UIScreen.main.bounds.width * UIScreen.main.scale)
    loadImage(id: id, size: size, thumbnail: false, requestId: requestId, result: result)
  }

  private func loadImage(id: String?, size: Int, thumbnail: Bool, requestId: String?, result: @escaping FlutterResult) {
    let ticket = photoRequests.begin(requestId, result: result)
    guard let id else {
      photoRequests.finish(ticket, with: FlutterError(code: "missing_asset_id", message: "Missing asset id", details: nil))
      return
    }
    guard let asset = fetchAsset(id: id), asset.localIdentifier == id else {
      photoRequests.finish(ticket, with: nil)
      return
    }
    let options = PHImageRequestOptions()
    options.deliveryMode = thumbnail ? .opportunistic : .highQualityFormat
    options.resizeMode = thumbnail ? .fast : .exact
    options.isNetworkAccessAllowed = true
    options.isSynchronous = false
    let target = CGSize(width: max(1, size), height: max(1, size))
    let compression: CGFloat = thumbnail ? 0.72 : 0.85
    ticket.nativeID = imageManager.requestImage(for: asset, targetSize: target,
        contentMode: thumbnail ? .aspectFill : .aspectFit, options: options) { image, info in
      let cancelled = info?[PHImageCancelledKey] as? Bool ?? false
      let error = info?[PHImageErrorKey] as? NSError
      let degraded = info?[PHImageResultIsDegradedKey] as? Bool ?? false
      guard cancelled || error != nil || !degraded else { return }
      // Always enqueue. Photos may callback synchronously before requestImage
      // returns its cancellation handle, including for an already cached photo.
      DispatchQueue.main.async {
        guard self.photoRequests.claimFinal(ticket) else { return }
        if cancelled {
          self.photoRequests.finish(ticket, with: nil)
        } else if let error {
          self.photoRequests.finish(ticket, with: FlutterError(code: "phasset_error", message: error.localizedDescription, details: nil))
        } else if let image {
          let encode = DispatchWorkItem {
            let bytes = image.jpegData(compressionQuality: compression)
            DispatchQueue.main.async {
              self.photoRequests.finish(ticket, with: bytes.map { FlutterStandardTypedData(bytes: $0) })
            }
          }
          ticket.encoding = encode
          self.imageEncodingQueue.async(execute: encode)
        } else {
          self.photoRequests.finish(ticket, with: nil)
        }
      }
    }
  }

  private func fetchAsset(id: String?) -> PHAsset? {
    guard let id else { return nil }
    return PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject
  }

  private func setFavorite(id: String?, favorite: Bool, result: @escaping FlutterResult) {
    guard let asset = fetchAsset(id: id) else {
      result(false)
      return
    }
    PHPhotoLibrary.shared().performChanges {
      PHAssetChangeRequest(for: asset).isFavorite = favorite
    } completionHandler: { success, _ in
      DispatchQueue.main.async { result(success) }
    }
  }

  private func presentShareSheet(id: String?, result: @escaping FlutterResult) {
    guard let asset = fetchAsset(id: id) else {
      result(false)
      return
    }
    let scale = UIScreen.main.scale
    let targetSize = CGSize(width: UIScreen.main.bounds.width * scale, height: UIScreen.main.bounds.height * scale)
    let options = PHImageRequestOptions()
    options.deliveryMode = .highQualityFormat
    options.isNetworkAccessAllowed = true
    imageManager.requestImage(for: asset, targetSize: targetSize, contentMode: .aspectFit, options: options) { image, _ in
      guard let image else {
        result(false)
        return
      }
      let controller = self.window?.rootViewController
      let activity = UIActivityViewController(activityItems: [image], applicationActivities: nil)
      // iPad requires an anchor; full-screen presentation avoids crashes.
      activity.popoverPresentationController?.sourceView = controller?.view
      controller?.present(activity, animated: true)
      result(true)
    }
  }

  private func loadVideoPlaybackUrl(id: String?, result: @escaping FlutterResult) {
    guard let asset = fetchAsset(id: id), asset.mediaType == .video else {
      result(nil)
      return
    }
    let options = PHVideoRequestOptions()
    options.deliveryMode = .highQualityFormat
    options.isNetworkAccessAllowed = true
    imageManager.requestAVAsset(forVideo: asset, options: options) { avAsset, _, _ in
      DispatchQueue.main.async {
        if let urlAsset = avAsset as? AVURLAsset {
          result(urlAsset.url.absoluteString)
        } else {
          result(nil)
        }
      }
    }
  }

  private func loadPlaceLabel(latitude: Double, longitude: Double, result: @escaping FlutterResult) {
    // City-level label only; exact coordinates never leave this method's key.
    let cacheKey = String(format: "%.2f,%.2f", latitude, longitude)
    if let cached = placeLabelCache[cacheKey] {
      result(cached)
      return
    }
    let location = CLLocation(latitude: latitude, longitude: longitude)
    geocoder.reverseGeocodeLocation(location) { placemarks, _ in
      let placemark = placemarks?.first
      let label = placemark?.locality
        ?? placemark?.subAdministrativeArea
        ?? placemark?.administrativeArea
      if let label {
        self.placeLabelCache[cacheKey] = label
      }
      DispatchQueue.main.async { result(label) }
    }
  }

  private func mediaPredicate(filter: String) -> NSPredicate? {
    switch filter {
    case "photo":
      return NSPredicate(format: "mediaType == %d", PHAssetMediaType.image.rawValue)
    case "video":
      return NSPredicate(format: "mediaType == %d", PHAssetMediaType.video.rawValue)
    default:
      return nil
    }
  }

  private func assetPayload(_ asset: PHAsset) -> [String: Any] {
    let isLivePhoto = asset.mediaSubtypes.contains(.photoLive)
    let type = asset.mediaType == .video ? "video" : (isLivePhoto ? "livePhoto" : "image")
    var payload: [String: Any] = [
      "id": asset.localIdentifier,
      "localIdentifier": asset.localIdentifier,
      "type": type,
      "durationMs": Int(asset.duration * 1000),
      "width": asset.pixelWidth,
      "height": asset.pixelHeight,
      "isFavorite": asset.isFavorite,
      "isLivePhoto": isLivePhoto
    ]
    if let creationDate = asset.creationDate {
      payload["creationDate"] = formatter.string(from: creationDate)
    }
    if let modificationDate = asset.modificationDate {
      payload["modificationDate"] = formatter.string(from: modificationDate)
    }
    if let location = asset.location {
      payload["latitude"] = location.coordinate.latitude
      payload["longitude"] = location.coordinate.longitude
    }
    return payload
  }
}
