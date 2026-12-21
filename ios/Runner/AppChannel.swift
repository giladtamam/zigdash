import AudioToolbox
import Flutter
import Network
import UIKit
import WidgetKit

/// The iOS side of `zigdash/app` (MainActivity.kt on Android). Methods with
/// no iOS counterpart (tiles, widgets, screen pinning, VAPID keys) answer
/// notImplemented, which the Dart callers already treat as "not here".
final class AppChannel {
  private let channel: FlutterMethodChannel
  private var alarm: Timer?

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "zigdash/app", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result)
    }
  }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any]
    switch call.method {
    case "timeZoneId":
      result(TimeZone.current.identifier)
    case "isTestDevice":
      result(false)
    case "takeAction":
      result(nil)
    case "setBrightness":
      // -1 returns to the system's; iOS has no per-window brightness, so
      // the screen's is set and restored.
      let value = (args?["value"] as? Double) ?? -1
      Brightness.set(value < 0 ? nil : CGFloat(value))
      result(nil)
    case "alarmSound":
      setAlarm((args?["on"] as? Bool) ?? false)
      result(nil)
    case "shareText":
      result(share([(args?["text"] as? String) ?? ""]))
    case "shareImage":
      // The network map's picture (network_map_share.dart): one PNG from the
      // share folder, and a line of text. False when the file isn't there.
      guard let file = sharedPicture(args?["name"] as? String) else {
        result(false)
        return
      }
      // Assign to Contact would need a Contacts permission text ZigDash
      // doesn't have (and a map is no contact photo); Save Image has its
      // NSPhotoLibraryAddUsageDescription.
      result(share([file, (args?["text"] as? String) ?? ""], excluding: [.assignToContact]))
    case "shareWidgets":
      // ios_widgets.dart: the widgets' data and the direct Homes' passwords.
      WidgetStore.defaults.set(args?["data"] as? String, forKey: WidgetStore.dataKey)
      WidgetStore.setPasswords((args?["passwords"] as? [String: String]) ?? [:])
      // Builds up to 162 were signed without the App Group, so their copy is
      // in the app's own preferences, where a deleted home would stay.
      let own = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Preferences/\(WidgetStore.group).plist")
      try? FileManager.default.removeItem(at: own)
      WidgetCenter.shared.reloadAllTimelines()
      result(nil)
    case "findServices":
      // Kept alive by its own callback until the timeout.
      let finder = ServiceFinder()
      finder.find(type: (args?["type"] as? String) ?? "",
                  timeoutMs: (args?["timeoutMs"] as? Int) ?? 3000) { services in
        _ = finder
        result(services)
      }
    case "localNetworkAccess":
      // Kept alive by its own callback until it is answered.
      let access = LocalNetworkCheck()
      access.check(timeoutMs: (args?["timeoutMs"] as? Int) ?? 60000) { answer in
        _ = access
        result(answer)
      }
    case "openWifiSettings":
      // iOS only opens the app's own page in Settings.
      if let url = URL(string: UIApplication.openSettingsURLString) {
        UIApplication.shared.open(url)
      }
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  /// The share sheet for [items] (Ask your AI's text; the network map's
  /// picture and its line). True: a share sheet is up, or on its way (UIKit
  /// opens it a moment later). False when there's no window to show it from,
  /// and the caller copies or says so instead.
  private func share(_ items: [Any], excluding: [UIActivity.ActivityType] = []) -> Bool {
    guard let root = UIApplication.shared.connectedScenes
      .compactMap({ ($0 as? UIWindowScene)?.keyWindow?.rootViewController }).first
    else { return false }
    // The topmost controller that stays: a sheet on its way out (Share
    // tapped again right after closing one) is not one to present from.
    var top = root
    while let presented = top.presentedViewController, !presented.isBeingDismissed { top = presented }
    // Tapped twice: one sheet is enough.
    if top is UIActivityViewController { return true }
    let present = {
      // Still one there: it was dragged half closed and let go.
      guard top.presentedViewController == nil else { return }
      let sheet = UIActivityViewController(activityItems: items, applicationActivities: nil)
      sheet.excludedActivityTypes = excluding
      // iPad shows it as a popover, which needs an anchor.
      if let popover = sheet.popoverPresentationController {
        popover.sourceView = top.view
        popover.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.maxY - 80, width: 0, height: 0)
        popover.permittedArrowDirections = []
      }
      top.present(sheet, animated: true)
    }
    // UIKit drops a presentation made while another one moves, so it waits.
    if let moving = top.transitionCoordinator {
      moving.animate(alongsideTransition: nil) { _ in present() }
    } else {
      present()
    }
    return true
  }

  /// [name] in the share folder Dart writes to (getTemporaryDirectory() is
  /// Library/Caches on iOS), or nil when it isn't a plain file name there
  /// (no folders, no dot files, no NUL) or isn't a regular file there (no
  /// link to one elsewhere). ShareFiles.resolve on Android.
  private func sharedPicture(_ name: String?) -> URL? {
    // By their bytes: a text search misses a dot or slash with an accent
    // after it.
    guard let name = name, let first = name.utf8.first, first != UInt8(ascii: "."),
          !name.utf8.contains(UInt8(ascii: "/")), !name.utf8.contains(0),
          let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
    else { return nil }
    let file = caches.appendingPathComponent("share", isDirectory: true)
      .appendingPathComponent(name, isDirectory: false)
    let type = try? FileManager.default.attributesOfItem(atPath: file.path)[.type] as? FileAttributeType
    return type == .typeRegular ? file : nil
  }

  /// The alert tone, repeated every two seconds while on (alarm takeover).
  private func setAlarm(_ on: Bool) {
    alarm?.invalidate()
    alarm = nil
    guard on else { return }
    AudioServicesPlayAlertSound(SystemSoundID(1005))
    alarm = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { _ in
      AudioServicesPlayAlertSound(SystemSoundID(1005))
    }
  }
}

/// Remembers the user's brightness before the wall display dims, so "the
/// system's" can be restored.
private enum Brightness {
  static var saved: CGFloat?

  static func set(_ value: CGFloat?) {
    guard let screen = UIApplication.shared.connectedScenes
      .compactMap({ ($0 as? UIWindowScene)?.screen }).first
    else { return }
    if let value {
      if saved == nil { saved = screen.brightness }
      screen.brightness = value
    } else if let restore = saved {
      screen.brightness = restore
      saved = nil
    }
  }
}

/// Asks for Local Network access and says how it ended (build 97): the
/// first scan used to run while Apple's prompt was still open, and found
/// nothing. Advertises `_zigdash._tcp` and browses for it (listed under
/// NSBonjourServices): seeing its own service means granted, a DNS policy
/// error means denied. While the prompt is open, neither happens.
final class LocalNetworkCheck {
  private var listener: NWListener?
  private var browser: NWBrowser?
  private var done: ((String) -> Void)?

  func check(timeoutMs: Int, done: @escaping (String) -> Void) {
    self.done = done
    let params = NWParameters.tcp
    params.includePeerToPeer = false
    do {
      let listener = try NWListener(using: params)
      listener.service = NWListener.Service(name: UUID().uuidString, type: "_zigdash._tcp")
      listener.newConnectionHandler = { $0.cancel() }
      listener.stateUpdateHandler = { [weak self] state in
        if case .failed = state { self?.finish("unknown") }
      }
      self.listener = listener
      listener.start(queue: .main)
    } catch {
      finish("unknown")
      return
    }
    let browser = NWBrowser(for: .bonjour(type: "_zigdash._tcp", domain: nil), using: params)
    browser.stateUpdateHandler = { [weak self] state in
      if case .waiting(let error) = state, case .dns(let code) = error,
         code == DNSServiceErrorType(kDNSServiceErr_PolicyDenied) {
        self?.finish("denied")
      }
    }
    browser.browseResultsChangedHandler = { [weak self] results, _ in
      if !results.isEmpty { self?.finish("granted") }
    }
    self.browser = browser
    browser.start(queue: .main)
    DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(timeoutMs)) { [weak self] in
      self?.finish("unknown")
    }
  }

  private func finish(_ answer: String) {
    guard let done else { return }
    self.done = nil
    browser?.cancel()
    listener?.cancel()
    browser = nil
    listener = nil
    done(answer)
  }
}
