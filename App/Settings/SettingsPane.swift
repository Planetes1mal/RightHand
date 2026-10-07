import SwiftUI

enum SettingsPane: String, CaseIterable, Identifiable {
    case menu, copyPath, openWith, shortcuts, advanced, about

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
        case .shortcuts: "command"
        case .advanced: "gearshape.2"
        case .about: "info.circle"
        }
    }
}

/// 每个窗格只在创建时建立一次宿主，保存配置不会重建输入框。
struct SettingsPaneContent: View {
    let pane: SettingsPane
    let showAdvanced: () -> Void

    @ViewBuilder var body: some View {
        switch pane {
        case .menu: MenuEditorPage()
        case .copyPath: CopyPathPage()
        case .openWith: OpenWithPane()
        case .shortcuts: QuickMenuPage(showPermissions: showAdvanced)
        case .advanced: AdvancedPane()
        case .about: AboutPane()
        }
    }
}
