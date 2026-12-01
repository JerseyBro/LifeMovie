import XCTest
import Photos
import UIKit
@testable import Runner

class RunnerTests: XCTestCase {
  @MainActor
  func testPhotoCancellationRejectsLateEncodingAndCannotClearAReusedID() {
    var cancelled: [PHImageRequestID] = []
    let requests = PhotoImageRequests { cancelled.append($0) }
    var firstReplies: [String?] = []
    let old = requests.begin("slot") { firstReplies.append($0 as? String) }
    old.nativeID = 11
    XCTAssertTrue(requests.claimFinal(old))
    let encoding = DispatchWorkItem {}
    old.encoding = encoding

    var nextReplies: [String?] = []
    let next = requests.begin("slot") { nextReplies.append($0 as? String) }
    next.nativeID = 12
    XCTAssertTrue(encoding.isCancelled)
    XCTAssertEqual(firstReplies, [nil])
    requests.finish(old, with: "stale encoded image")
    XCTAssertFalse(requests.claimFinal(old))
    requests.cancel("slot")
    requests.cancel("slot")
    XCTAssertEqual(cancelled, [11, 12])
    XCTAssertEqual(firstReplies, [nil])
    XCTAssertEqual(nextReplies, [nil])
  }

  @MainActor
  func testOnlyFirstFinalImageResultIsDeliveredForNamedAndUnnamedRequests() {
    var cancelled: [PHImageRequestID] = []
    let requests = PhotoImageRequests { cancelled.append($0) }
    for key: String? in ["item", nil] {
      var replies: [String?] = []
      let ticket = requests.begin(key) { replies.append($0 as? String) }
      ticket.nativeID = 13
      XCTAssertTrue(requests.claimFinal(ticket))
      XCTAssertFalse(requests.claimFinal(ticket))
      requests.finish(ticket, with: "image")
      requests.finish(ticket, with: "duplicate")
      requests.cancel(key)
      XCTAssertFalse(requests.claimFinal(ticket))
      XCTAssertEqual(replies, ["image"])
    }
    XCTAssertTrue(cancelled.isEmpty)
  }

  @MainActor
  func testReleasingLivePhotoCancelsRequestAndIgnoresLateFailure() async {
    var callback: ((PHLivePhoto?) -> Void)?
    var cancelled = 0
    let host = LivePhotoPlayback(frame: CGRect(x: 0, y: 0, width: 390, height: 844),
                                 unavailable: "Unavailable") { size, result in
      XCTAssertLessThanOrEqual(max(size.width, size.height), 2200)
      callback = result
      return { cancelled += 1 }
    }
    let window = UIWindow(frame: host.bounds)
    window.addSubview(host)
    host.layoutIfNeeded()
    XCTAssertNotNil(callback)
    host.removeFromSuperview()
    XCTAssertEqual(cancelled, 1)
    callback?(nil)
    await Task.yield()
    XCTAssertTrue(host.subviews.compactMap { $0 as? UILabel }.allSatisfy(\.isHidden))
  }

  @MainActor
  func testUnavailableLivePhotoShowsFallbackWithoutAskingForAccess() async {
    var requests = 0
    let host = LivePhotoPlayback(frame: CGRect(x: 0, y: 0, width: 390, height: 844),
                                 unavailable: "Unavailable") { _, result in
      requests += 1
      result(nil)
      return {}
    }
    let window = UIWindow(frame: host.bounds)
    window.addSubview(host)
    host.layoutIfNeeded()
    await withCheckedContinuation { continuation in
      DispatchQueue.main.async { continuation.resume() }
    }
    XCTAssertEqual(requests, 1)
    XCTAssertEqual(host.subviews.compactMap { $0 as? UILabel }.first { !$0.isHidden }?.text, "Unavailable")
  }
  @MainActor
  func testLegacyPickerWaitsForPresentationAndDismissalWithoutPhotoChanges() {
    // A sheet can appear on the next run-loop turn. Cancel, Done without edits,
    // and Done after removing the last selected item all end with the same dismissal.
    var observations = [false, true, true, false]
    let dismissed = expectation(description: "picker actually closed")
    waitForLegacyPickerDismissal(isPresented: { observations.removeFirst() }) { success in
      XCTAssertTrue(success)
      XCTAssertTrue(observations.isEmpty)
      dismissed.fulfill()
    }
    wait(for: [dismissed], timeout: 2)
  }

  @MainActor
  func testLegacyPickerRejectsAnUnavailablePresentation() {
    var completed: Bool?
    waitForLegacyPickerDismissal(presentationDeadline: .now(), isPresented: { false }) {
      completed = $0
    }
    XCTAssertEqual(completed, false)
  }

  @MainActor
  func testLegacyPickerNeverTimesOutWhileUserIsChoosing() {
    var observations = [true, true, false]
    let dismissed = expectation(description: "picker closed after choosing")
    waitForLegacyPickerDismissal(
      presentationDeadline: .now(), isPresented: { observations.removeFirst() }
    ) { success in
      XCTAssertTrue(success)
      XCTAssertTrue(observations.isEmpty)
      dismissed.fulfill()
    }
    wait(for: [dismissed], timeout: 2)
  }
}
