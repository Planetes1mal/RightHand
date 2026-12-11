import Observation
import SwiftUI

enum SettingsPane: String, CaseIterable, Identifiable {
    case menu, copyPath, openWith, transfer, shortcuts, finderEnhancements, advanced, about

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
        case .menu: localized("菜单")
        case .copyPath: localized("复制路径")
        case .openWith: localized("打开方式")
        case .transfer: localized("文件归档")
        case .shortcuts: localized("快捷键")
        case .finderEnhancements: localized("访达增强")
        case .advanced: localized("高级")
        case .about: localized("关于")
        }
    }

    var symbol: String {
        switch self {
        case .menu: "list.bullet"
        case .copyPath: "doc.on.clipboard"
        case .openWith: "arrow.up.forward.app"
        case .transfer: "folder.badge.plus"
        case .shortcuts: "command"
        case .finderEnhancements: "square.grid.2x2"
        case .advanced: "gearshape.2"
        case .about: "info.circle"
        }
    }
}

@Observable
final class SettingsNavigation {
    var pane: SettingsPane

    init(pane: SettingsPane) { self.pane = pane }
}

extension AppModel {
    var needsAttention: Bool {
        if !extensionEnabled || agentStatus != .enabled { return true }
        if finderEnhancementPermissionMessage != nil { return true }
        guard let agentRuntime else { return false }
        let shortcutsInUse = config.quickMenu.enabled || config.shortcuts.contains(where: \.enabled)
        return shortcutsInUse && (!agentRuntime.accessibilityTrusted || agentRuntime.finderAutomation != .granted)
    }
}

struct SettingsSidebar: View {
    @Environment(AppModel.self) private var model
    let navigation: SettingsNavigation
    let select: (SettingsPane) -> Void

    private static let features: [SettingsPane] = [.menu, .copyPath, .openWith, .transfer, .shortcuts, .finderEnhancements]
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
            HStack(spacing: 4) {
                Label(pane.title, systemImage: pane.symbol)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                if pane == .advanced, model.needsAttention {
                    Spacer(minLength: 0)
                    Image(systemName: "exclamationmark.circle.fill")
                        .foregroundStyle(.orange)
                        .help("有需要处理的项目")
                        .accessibilityLabel("有需要处理的项目")
                }
            }
            .tag(pane)
        }
    }
}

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
        case .finderEnhancements: FinderEnhancementsPane(showPermissions: showAdvanced)
        case .advanced: AdvancedPane()
        case .about: AboutPane()
        }
    }
}
