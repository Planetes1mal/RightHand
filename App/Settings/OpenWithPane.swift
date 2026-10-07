import AppKit
import Combine
import RightHandKit
import SwiftUI
import UniformTypeIdentifiers

struct OpenWithPane: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            PaneGroup {
                AppChoiceRow(
                    title: "在终端打开", symbol: "apple.terminal", appKind: "终端",
                    menuTitle: MenuAction.openInTerminal.title(using: model.config), catalog: AppCatalog.terminals,
                    selection: model.config.openWith.terminal, choose: model.setTerminal,
                    invalidApp: model.reportUnusableApp
                )
                Divider()
                AppChoiceRow(
                    title: "用编辑器打开", symbol: "chevron.left.forwardslash.chevron.right", appKind: "编辑器",
                    menuTitle: MenuAction.openInEditor.title(using: model.config), catalog: AppCatalog.editors,
                    selection: model.config.openWith.editor, choose: model.setEditor,
                    invalidApp: model.reportUnusableApp
                )
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("列表里是这台 Mac 上装了的 App，选「其他…」可以挑任意 App。")
                Text("有些终端打不开指定的文件夹，换了之后右键试一下。")
            }
            .font(.callout)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 4)
        }
        .frame(width: 516)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(.top, 20)
    }
}

private struct AppChoiceRow: View {
    let title: String
    let symbol: String
    let appKind: String
    let menuTitle: String
    let catalog: [AppChoice]
    let selection: AppChoice
    let choose: (AppChoice) -> Void
    let invalidApp: () -> Void
    @State private var installedURLs: [String: URL] = [:]

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 17))
                .foregroundStyle(Color.accentColor)
                .frame(width: 28, height: 28)
                .background(Color.accentColor.opacity(0.10), in: RoundedRectangle(cornerRadius: 6))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text("菜单里显示为「\(menuTitle)」")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            AppChoicePopup(
                title: "选择\(appKind) App", choices: choices, installedURLs: installedURLs,
                selection: selection, choose: choose, chooseOther: chooseOtherApp
            )
            .frame(width: 180, height: 26)
        }
        .frame(height: 60)
        .onAppear(perform: refreshInstalledApps)
        .onChange(of: selection) { _, _ in refreshInstalledApps() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refreshInstalledApps()
        }
    }

    private var choices: [AppChoice] {
        var choices = catalog.filter { installedURLs[$0.bundleID] != nil }
        if let index = choices.firstIndex(where: { $0.bundleID == selection.bundleID }) {
            choices[index] = selection
        } else {
            choices.append(selection)
        }
        return choices
    }

    private func refreshInstalledApps() {
        var urls: [String: URL] = [:]
        for choice in catalog + [selection] {
            urls[choice.bundleID] = NSWorkspace.shared.urlForApplication(withBundleIdentifier: choice.bundleID)
        }
        installedURLs = urls
    }

    private func chooseOtherApp() {
        let panel = NSOpenPanel()
        panel.title = "选择\(appKind) App"
        panel.allowedContentTypes = [.applicationBundle]
        panel.directoryURL = URL(filePath: "/Applications", directoryHint: .isDirectory)
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            guard let bundleID = Bundle(url: url)?.bundleIdentifier, !bundleID.isEmpty else {
                invalidApp()
                return
            }
            let displayName = FileManager.default.displayName(atPath: url.path)
            let name = displayName.hasSuffix(".app") ? String(displayName.dropLast(4)) : displayName
            choose(AppChoice(bundleID: bundleID, name: name))
        }
    }
}

/// 菜单中的内联 Picker 保留系统的选中标记，外层按钮显示当前 App。
private struct AppChoicePopup: View {
    let title: String
    let choices: [AppChoice]
    let installedURLs: [String: URL]
    let selection: AppChoice
    let choose: (AppChoice) -> Void
    let chooseOther: () -> Void

    var body: some View {
        Menu {
            Picker(title, selection: Binding(
                get: { selection.bundleID },
                set: { bundleID in
                    if let choice = choices.first(where: { $0.bundleID == bundleID }) { choose(choice) }
                }
            )) {
                ForEach(choices, id: \.bundleID) { choice in
                    appLabel(choice).tag(choice.bundleID)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
            Divider()
            Button("其他…", action: chooseOther)
        } label: {
            appLabel(selection)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .menuStyle(.borderedButton)
        .accessibilityLabel(title)
    }

    private func appLabel(_ choice: AppChoice) -> some View {
        HStack(spacing: 8) {
            if let url = installedURLs[choice.bundleID] {
                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                    .resizable()
                    .renderingMode(.original)
                    .frame(width: 18, height: 18)
            } else {
                Image(systemName: "app.dashed")
                    .frame(width: 18, height: 18)
            }
            Text(choice.name + (installedURLs[choice.bundleID] == nil ? "（未安装）" : ""))
                .lineLimit(1)
        }
    }
}
