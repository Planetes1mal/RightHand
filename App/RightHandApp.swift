import SwiftUI

struct RightHandApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var model = AppModel()

    var body: some Scene {
        Window("右手", id: "main") {
            SettingsRootView()
                .environment(model)
        }
        .defaultSize(width: 900, height: 640)
        .windowResizability(.contentMinSize)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    // 设置 App 只是个配置界面，关掉窗口就退出；右键菜单靠扩展和后台服务，不受影响
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}
