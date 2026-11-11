import Observation
import SwiftUI

enum SettingsPane: String, CaseIterable, Identifiable {
    case menu, copyPath, openWith, transfer, shortcuts, advanced, about

    var id: String { rawValue }

    init(savedPage: String) {
        switch savedPage {
        case "overview": self = .advanced
        case "quickMenu": self = .shortcuts
        default: self = Self(rawValue: savedPage) ?? .menu
        }
    }

    var title: String {
        switch self {
        case .menu: "菜单"
        case .copyPath: "复制路径"
        case .openWith: "打开方式"
        case .transfer: "文件归档"
        case .shortcuts: "快捷键"
        case .advanced: "高级"
        case .about: "关于"
        }
    }

    var symbol: String {
        switch self {
        case .menu: "list.bullet"
        case .copyPath: "doc.on.clipboard"
        case .openWith: "arrow.up.forward.app"
        case .transfer: "folder.badge.plus"
        case .shortcuts: "command"
        case .advanced: "gearshape.2"
        case .about: "info.circle"
        }
    }
}

/// 侧边栏当前选中的窗格。窗口控制器改它，侧边栏跟着变。
@Observable
final class SettingsNavigation {
    var pane: SettingsPane

    init(pane: SettingsPane) { self.pane = pane }
}

struct SettingsSidebar: View {
    let navigation: SettingsNavigation
    let select: (SettingsPane) -> Void

    private static let features: [SettingsPane] = [.menu, .copyPath, .openWith, .transfer, .shortcuts]
    private static let application: [SettingsPane] = [.advanced, .about]

    var body: some View {
        let current = navigation.pane
        List(selection: Binding<SettingsPane?>(
            get: { current },
            set: { if let pane = $0 { select(pane) } }
        )) {
            Section { rows(Self.features) }
            Section { rows(Self.application) }
        }
        .listStyle(.sidebar)
        .accessibilityLabel("设置窗格")
    }

    private func rows(_ panes: [SettingsPane]) -> some View {
        ForEach(panes) { pane in
            Label(pane.title, systemImage: pane.symbol).tag(pane)
        }
    }
}

/// 每个窗格只在创建时建立一次宿主，保存配置不会重建输入框。
struct SettingsPaneContent: View {
    let pane: SettingsPane
    let showAdvanced: () -> Void

    @ViewBuilder var body: some View {
        switch pane {
        case .menu: MenuPane()
        case .copyPath: CopyPathPane()
        case .openWith: OpenWithPane()
        case .transfer: TransferPane()
        case .shortcuts: ShortcutsPane(showPermissions: showAdvanced)
        case .advanced: AdvancedPane()
        case .about: AboutPane()
        }
    }
}
