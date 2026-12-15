import Flutter
import UIKit
import XCTest
@testable import Runner

// AppChannel.swift, called as Dart calls it. CI has no Mac, so run it by hand
// when AppChannel changes, on an iPhone and an iPad:
//   tool/flutter build ios --config-only --debug --simulator --flavor appstore
//   cd ios && xcodebuild test -workspace Runner.xcworkspace -scheme appstore \
//     -xcconfig RunnerTests/RunnerTests.xcconfig \
//     -destination 'platform=iOS Simulator,name=iPhone 17'

/// Keeps the handler AppChannel registers, and calls it with the bytes Dart
/// sends. (Swift's own encoder ends a text at a NUL; Dart's doesn't.)
private final class FakeMessenger: NSObject, FlutterBinaryMessenger {
  private var handler: FlutterBinaryMessageHandler?

  func send(onChannel channel: String, message: Data?) {}
  func send(onChannel channel: String, message: Data?, binaryReply callback: FlutterBinaryReply?) {}
  func setMessageHandlerOnChannel(
    _ channel: String, binaryMessageHandler handler: FlutterBinaryMessageHandler?
  ) -> FlutterBinaryMessengerConnection {
    self.handler = handler
    return 1
  }
  func cleanUpConnection(_ connection: FlutterBinaryMessengerConnection) {}

  func call(_ method: String, _ arguments: [String: String]) -> Any? {
    // Dart's StandardMethodCodec: the method, then a map (13) of texts (7),
    // each with its length in one byte (these are all under 254).
    func text(_ s: String) -> Data { Data([7, UInt8(s.utf8.count)]) + Data(s.utf8) }
    var message = text(method) + Data([13, UInt8(arguments.count)])
    for (key, value) in arguments { message += text(key) + text(value) }
    var answer: Any?
    handler?(message) { data in
      if let data = data { answer = FlutterStandardMethodCodec.sharedInstance().decodeEnvelope(data) }
    }
    return answer
  }
}

final class WidgetDataTests: XCTestCase {
  func testTheCopyOfABuildWithoutTheAppGroupIsRemoved() throws {
    let messenger = FakeMessenger()
    let channel = AppChannel(messenger: messenger)
    let own = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0]
      .appendingPathComponent("Preferences/\(WidgetStore.group).plist")
    try Data("old".utf8).write(to: own)

    _ = messenger.call("shareWidgets", ["data": "{}"])

    XCTAssertFalse(FileManager.default.fileExists(atPath: own.path))
    XCTAssertEqual(WidgetStore.defaults.string(forKey: WidgetStore.dataKey), "{}", "where the widget reads")
    withExtendedLifetime(channel) {}
  }
}

final class ShareSheetTests: XCTestCase {
  private let messenger = FakeMessenger()
  private var channel: AppChannel!
  private var root: UIViewController!
  private var folder: URL!

  override func setUpWithError() throws {
    channel = AppChannel(messenger: messenger)
    let found = wait { () -> UIViewController? in
      UIApplication.shared.connectedScenes
        .compactMap { ($0 as? UIWindowScene)?.keyWindow?.rootViewController }.first
    }
    root = try XCTUnwrap(found, "the app's window")
    let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
    folder = caches.appendingPathComponent("share", isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  }

  override func tearDown() {
    root.dismiss(animated: false)
    _ = wait { self.root.presentedViewController == nil ? true : nil }
    try? FileManager.default.removeItem(at: folder)
  }

  /// What Dart is told: true, a share sheet is up or on its way.
  private func call(_ method: String, _ arguments: [String: String]) -> Bool? {
    messenger.call(method, arguments) as? Bool
  }

  /// The share sheet on screen and at rest, other than [old].
  private func sheet(not old: UIViewController? = nil) -> UIViewController? {
    wait {
      guard let top = self.root.presentedViewController, top is UIActivityViewController, top !== old,
            !top.isBeingPresented, !top.isBeingDismissed
      else { return nil }
      return top
    }
  }

  /// Runs the main loop until [value] has an answer, five seconds at most.
  private func wait<T>(_ value: () -> T?) -> T? {
    let end = Date(timeIntervalSinceNow: 5)
    while Date() < end {
      if let found = value() { return found }
      RunLoop.current.run(mode: .default, before: Date(timeIntervalSinceNow: 0.02))
    }
    return value()
  }

  func testShareAgainWhileTheLastSheetCloses() throws {
    XCTAssertEqual(call("shareText", ["text": "one"]), true)
    let first = try XCTUnwrap(sheet(), "the first sheet")

    root.dismiss(animated: true)
    XCTAssertTrue(first.isBeingDismissed, "still on its way out")
    XCTAssertEqual(call("shareText", ["text": "two"]), true)

    XCTAssertNotNil(sheet(not: first), "Dart was told it opened, so it has to")
  }

  func testTappedTwiceOpensOneSheet() throws {
    XCTAssertEqual(call("shareText", ["text": "one"]), true)
    XCTAssertEqual(call("shareText", ["text": "one"]), true, "at once")
    let first = try XCTUnwrap(wait { self.root.presentedViewController })
    XCTAssertTrue(first.isBeingPresented, "still on its way in")
    XCTAssertEqual(call("shareText", ["text": "one"]), true, "while it opens")
    XCTAssertIdentical(sheet(), first)
    XCTAssertEqual(call("shareText", ["text": "one"]), true, "once it's up")

    XCTAssertNil(wait { first.presentedViewController }, "a second sheet on the first")
    XCTAssertIdentical(root.presentedViewController, first)
  }

  func testOnlyARegularFileInTheShareFolderIsShared() throws {
    let files = FileManager.default
    let outside = folder.deletingLastPathComponent().appendingPathComponent("outside.png")
    try Data("png".utf8).write(to: outside)
    defer { try? files.removeItem(at: outside) }
    try Data("png".utf8).write(to: folder.appendingPathComponent("map.png"))
    try Data("png".utf8).write(to: folder.appendingPathComponent(".hidden"))
    try Data("png".utf8).write(to: folder.appendingPathComponent(".\u{301}.png"))
    try files.createDirectory(at: folder.appendingPathComponent("folder.png"), withIntermediateDirectories: true)
    try Data("png".utf8).write(to: folder.appendingPathComponent("folder.png/\u{301}.png"))
    try files.createSymbolicLink(at: folder.appendingPathComponent("link.png"), withDestinationURL: outside)

    for name in ["", ".hidden", ".\u{301}.png", "../share/map.png", "folder.png", "folder.png/\u{301}.png",
                 "link.png", "map.png\0", "missing.png"] {
      XCTAssertEqual(call("shareImage", ["name": name, "text": ""]), false, "[\(name)]")
      XCTAssertNil(root.presentedViewController, "[\(name)] opened nothing")
    }
    XCTAssertEqual(call("shareImage", ["name": "map.png", "text": "My map"]), true)
    XCTAssertNotNil(sheet())
  }
}
