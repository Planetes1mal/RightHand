import Combine
import SwiftUI

enum SettingsPage: String, CaseIterable, Identifiable {
    case overview, menu, openWith, copyPath, quickMenu, about

    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: "概览"
        case .menu: "菜单"
        case .openWith: "打开方式"
        case .copyPath: "复制路径"
        case .quickMenu: "快捷键菜单"
        case .about: "关于"
        }
    }

    var symbol: String {
        switch self {
        case .overview: "gauge.with.dots.needle.33percent"
        case .menu: "list.bullet.rectangle"
        case .openWith: "arrow.up.forward.app"
        case .copyPath: "doc.on.clipboard"
        case .quickMenu: "command"
        case .about: "info.circle"
        }
    }
}

struct SettingsRootView: View {
    @Environment(AppModel.self) private var model
    @SceneStorage("settingsPage") private var selectedPage = SettingsPage.overview.rawValue

    var body: some View {
        NavigationSplitView {
            List(SettingsPage.allCases, selection: Binding<SettingsPage?>(
                get: { SettingsPage(rawValue: selectedPage) ?? .overview },
                set: { if let page = $0 { select(page) } }
            )) { page in
                Label(page.title, systemImage: page.symbol).tag(page)
            }
            .navigationSplitViewColumnWidth(min: 170, ideal: 185, max: 220)
        } detail: {
            VStack(spacing: 0) {
                pageContent
                if let error = model.lastError {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                }
            }
            .navigationTitle((SettingsPage(rawValue: selectedPage) ?? .overview).title)
        }
        .navigationSplitViewStyle(.balanced)
        .frame(minWidth: 760, minHeight: 520)
        .task {
            // 关闭窗口会退出 App，SceneStorage 不足以跨此次退出恢复页面。
            // 这里只读配置，用户切换页面时才写回。
            selectedPage = (SettingsPage(rawValue: model.config.settingsWindow.lastPage) ?? .overview).rawValue
            model.refresh()
            if model.agentStatus == .enabled { await model.testConnection() }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            model.refresh()
        }
    }

    @ViewBuilder private var pageContent: some View {
        switch SettingsPage(rawValue: selectedPage) ?? .overview {
        case .overview: OverviewPage()
        case .menu: MenuEditorPage()
        case .openWith: OpenWithPage()
        case .copyPath: CopyPathPage()
        case .quickMenu: QuickMenuPage { select(.overview) }
        case .about: AboutPage()
        }
    }

    private func select(_ page: SettingsPage) {
        selectedPage = page.rawValue
        model.setSettingsPage(page.rawValue)
    }
}
