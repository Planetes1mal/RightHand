import Combine
import RightHandKit
import SwiftUI

@main
struct RightHandAgentApp: App {
    @NSApplicationDelegateAdaptor(AgentAppDelegate.self) private var appDelegate
    @ObservedObject private var menuBarIcon = MenuBarIcon.shared

    var body: some Scene {
        MenuBarExtra(localized("右手"), systemImage: "hand.point.up.left", isInserted: Binding(
            get: { menuBarIcon.isVisible },
            set: { menuBarIcon.setVisibleFromMenuBar($0) }
        )) {
            Group {
                Text(localized("右手后台服务 \(Bundle.main.shortVersion)"))
                Divider()
                if menuBarIcon.quickGoEnabled {
                    Button(localized("快速前往…")) { appDelegate.navigation.showQuickGo() }
                }
                if menuBarIcon.reopenEnabled {
                    Button(localized("重新打开最近关闭的文件夹")) { appDelegate.navigation.reopenLastClosed() }
                }
                if menuBarIcon.quickGoEnabled || menuBarIcon.reopenEnabled { Divider() }
                Button(localized("打开右手设置…")) { appDelegate.openSettingsApp() }
                Button(localized("退出后台服务")) { NSApplication.shared.terminate(nil) }
            }
            .pinnedLanguage()
        }
    }
}

final class MenuBarIcon: ObservableObject {
    static let shared = MenuBarIcon()
    @Published private(set) var isVisible = ActionRunner.configCache.current().showsMenuBarIcon
    @Published private(set) var language = ActionRunner.configCache.current().language

    @Published private(set) var quickGoEnabled = ActionRunner.configCache.current().finderEnhancements.quickGoEnabled
    @Published private(set) var reopenEnabled = ActionRunner.configCache.current().finderEnhancements.reopenEnabled

    func apply(_ config: RightHandConfig) {
        if quickGoEnabled != config.finderEnhancements.quickGoEnabled { quickGoEnabled = config.finderEnhancements.quickGoEnabled }
        if reopenEnabled != config.finderEnhancements.reopenEnabled { reopenEnabled = config.finderEnhancements.reopenEnabled }
        if isVisible != config.showsMenuBarIcon { isVisible = config.showsMenuBarIcon }
        if language != config.language { language = config.language }
    }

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
    nonisolated var shortVersion: String {
        object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
    }
}
