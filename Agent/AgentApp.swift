import SwiftUI

/// 后台服务。由 launchd 按需启动（设置 App 通过 SMAppService 注册），不显示 Dock 图标。
/// 菜单栏图标只是个状态入口，真正干活的是 `AgentService`。
@main
struct RightHandAgentApp: App {
    @NSApplicationDelegateAdaptor(AgentAppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra("右手", systemImage: "hand.point.up.left") {
            Text("右手后台服务 \(Bundle.main.shortVersion)")
            Divider()
            Button("打开右手设置…") { appDelegate.openSettingsApp() }
            Button("退出后台服务") { NSApplication.shared.terminate(nil) }
        }
    }
}

extension Bundle {
    // XPC 队列上也会用到，所以不隔离到主线程
    nonisolated var shortVersion: String {
        object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
    }
}
