import RightHandKit
import SwiftUI

struct RightHandApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Settings { EmptyView() }
            .commands {
                CommandGroup(replacing: .appSettings) {
                    SettingsCommand(appDelegate: appDelegate)
                }
                CommandGroup(before: .toolbar) {
                    PaneCommands(appDelegate: appDelegate)
                    Divider()
                }
            }
    }
}

/// 菜单栏里的命令没有窗格那样的环境，标题都经过 `localized`；
/// 写成视图并读取配置里的语言，语言一变菜单标题就跟着重算。
private struct SettingsCommand: View {
    let appDelegate: AppDelegate

    var body: some View {
        let _ = appDelegate.model.config.language
        Button(localized("设置…")) { appDelegate.showSettings() }
            .keyboardShortcut(",", modifiers: .command)
    }
}

private struct PaneCommands: View {
    let appDelegate: AppDelegate

    var body: some View {
        let _ = appDelegate.model.config.language
        ForEach(Array(SettingsPane.allCases.enumerated()), id: \.element) { index, pane in
            Button(pane.title) { appDelegate.showSettings(pane: pane) }
                .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel()
    private var settingsWindowController: SettingsWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        showSettings()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows _: Bool) -> Bool {
        showSettings()
        return false
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        model.refresh()
    }

    func showSettings(pane: SettingsPane? = nil) {
        if settingsWindowController == nil {
            model.refresh()
            let controller = SettingsWindowController(model: model)
            // 扩展或后台服务没启用时右键菜单不会出现，直接带到能处理的地方。
            if pane == nil, !model.extensionEnabled || model.agentStatus != .enabled {
                controller.select(.advanced)
            }
            settingsWindowController = controller
        }
        if let pane { settingsWindowController?.select(pane) }
        settingsWindowController?.showWindow(nil)
        settingsWindowController?.window?.makeKeyAndOrderFront(nil)
        NSApp.activate()
        model.refresh()
        Task { await model.testConnection() }
    }

    // 设置 App 只是个配置界面，关掉窗口就退出；右键菜单靠扩展和后台服务，不受影响。
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}
