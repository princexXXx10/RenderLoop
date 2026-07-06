import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate {

  private let audioAnalyzer = AudioAnalyzer()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)

    // Register platform channels for FFT data
    guard let controller = window?.rootViewController as? FlutterViewController else {
      return super.application(application, didFinishLaunchingWithOptions: launchOptions)
    }

    let messenger = controller.binaryMessenger

    // EventChannel: streams real-time FFT frequency data to Dart
    let eventChannel = FlutterEventChannel(
      name: "com.renderloop/fft",
      binaryMessenger: messenger
    )
    eventChannel.setStreamHandler(audioAnalyzer)

    // MethodChannel: start/stop the analyzer from Dart
    let methodChannel = FlutterMethodChannel(
      name: "com.renderloop/fft_ctl",
      binaryMessenger: messenger
    )
    methodChannel.setMethodCallHandler(audioAnalyzer.handle)

    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  override func applicationWillTerminate(_ application: UIApplication) {
    audioAnalyzer.dispose()
  }
}
