import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)
    // The install marker (lib/core/storage/install_binding.dart) stays out
    // of iCloud and device backups: a restored phone gets its own ids.
    if let controller = window?.rootViewController as? FlutterViewController {
      FlutterMethodChannel(name: "zigdash/no_backup", binaryMessenger: controller.binaryMessenger)
        .setMethodCallHandler { call, result in
          guard call.method == "exclude", let path = call.arguments as? String else {
            result(FlutterMethodNotImplemented)
            return
          }
          var url = URL(fileURLWithPath: path)
          var values = URLResourceValues()
          values.isExcludedFromBackup = true
          do {
            try url.setResourceValues(values)
            result(true)
          } catch {
            result(FlutterError(code: "failed", message: error.localizedDescription, details: nil))
          }
        }
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}
