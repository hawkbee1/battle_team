import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    registerHomeIndicator(engineBridge.pluginRegistry)
  }

  /// Answers `hide` (a Boolean) of the Dart side's `battle_team/home_indicator`
  /// channel with the home indicator of the app's view controller.
  private func registerHomeIndicator(_ registry: FlutterPluginRegistry) {
    guard let registrar = registry.registrar(forPlugin: "HomeIndicator") else { return }
    let channel = FlutterMethodChannel(
      name: "battle_team/home_indicator",
      binaryMessenger: registrar.messenger()
    )
    channel.setMethodCallHandler { call, result in
      guard call.method == "hide", let hide = call.arguments as? Bool else {
        result(FlutterMethodNotImplemented)
        return
      }
      let controllers = UIApplication.shared.connectedScenes
        .compactMap { ($0 as? UIWindowScene)?.windows }
        .flatMap { $0 }
        .compactMap { $0.rootViewController as? HomeIndicatorViewController }
      controllers.forEach { $0.hideHomeIndicator(hide) }
      result(nil)
    }
  }
}
