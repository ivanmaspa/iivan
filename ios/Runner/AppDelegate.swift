import Flutter
import UIKit
import os

@main
@objc class AppDelegate: FlutterAppDelegate {
    private let memoryChannelName = "com.iivan.app/memory"

    override func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        if let controller = window?.rootViewController as? FlutterViewController {
            let memoryChannel = FlutterMethodChannel(
                name: memoryChannelName,
                binaryMessenger: controller.binaryMessenger
            )

            memoryChannel.setMethodCallHandler { call, result in
                if call.method == "getMemoryInfo" {
                    let totalRam = Int64(ProcessInfo.processInfo.physicalMemory)
                    // os_proc_available_memory() возвращает точный остаток RAM до срабатывания Jetsam
                    let availableRam = Int64(os_proc_available_memory())

                    result([
                        "totalRamBytes": totalRam,
                        "availableRamBytes": availableRam,
                        "lowMemory": availableRam < 256 * 1024 * 1024
                    ])
                } else {
                    result(FlutterMethodNotImplemented)
                }
            }
        }

        GeneratedPluginRegistrant.register(with: self)
        return super.application(application, didFinishLaunchingWithOptions: launchOptions)
    }
}
