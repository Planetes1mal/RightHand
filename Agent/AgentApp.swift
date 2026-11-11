import Combine
import RightHandKit
import SwiftUI

/// 后台服务。由 launchd 按需启动（设置 App 通过 SMAppService 注册），不显示 Dock 图标。
/// 菜单栏图标只是个状态入口，真正干活的是 `AgentService`。
@main
struct RightHandAgentApp: App {
    @NSApplicationDelegateAdaptor(AgentAppDelegate.self) private var appDelegate
    @ObservedObject private var menuBarIcon = MenuBarIcon.shared

    var body: some Scene {
        MenuBarExtra("右手", systemImage: "hand.point.up.left", isInserted: Binding(
            get: { menuBarIcon.isVisible },
            set: { menuBarIcon.setVisibleFromMenuBar($0) }
        )) {
            Text("右手后台服务 \(Bundle.main.shortVersion)")
            Divider()
            Button("打开右手设置…") { appDelegate.openSettingsApp() }
            Button("退出后台服务") { NSApplication.shared.terminate(nil) }
        }
    }
}

/// 菜单栏图标显示与否。图标不显示时后台服务照常运行，设置从「右手」App 进入。
final class MenuBarIcon: ObservableObject {
    static let shared = MenuBarIcon()
    @Published private(set) var isVisible = ActionRunner.configCache.current().showsMenuBarIcon

    func apply(_ config: RightHandConfig) {
        if isVisible != config.showsMenuBarIcon { isVisible = config.showsMenuBarIcon }
    }

    /// 按住 ⌘ 把图标拖出菜单栏时，系统只改绑定值；写回配置，设置窗口才和实际一致。
    func setVisibleFromMenuBar(_ visible: Bool) {
        guard visible != isVisible else { return }
        isVisible = visible
        var config = ConfigStore.load()
        guard config.showsMenuBarIcon != visible else { return }
        config.showsMenuBarIcon = visible
        try? ConfigStore.save(config)
        ActionRunner.configCache.reload()
    }
}

extension Bundle {
    // XPC 队列上也会用到，所以不隔离到主线程
    nonisolated var shortVersion: String {
        object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
    }
}
