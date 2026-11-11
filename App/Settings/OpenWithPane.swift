import AppKit
import Combine
import RightHandKit
import SwiftUI
import UniformTypeIdentifiers

struct OpenWithPane: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        PaneGroup {
            AppChoiceRow(
                title: localized("终端"), chooserTitle: localized("选择终端 App"), catalog: AppCatalog.terminals,
                selection: model.config.openWith.terminal, choose: model.setTerminal,
                invalidApp: model.reportUnusableApp
            )
            Divider()
            AppChoiceRow(
                title: localized("编辑器"), chooserTitle: localized("选择编辑器 App"), catalog: AppCatalog.editors,
                selection: model.config.openWith.editor, choose: model.setEditor,
                invalidApp: model.reportUnusableApp
            )
        }
        .frame(width: SettingsLayout.formWidth)
        .padding(.top, 32)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

private struct AppChoiceRow: View {
    let title: String
    /// 弹出按钮的辅助功能标题，也是「其他…」面板的标题。
    let chooserTitle: String
    let catalog: [AppChoice]
    let selection: AppChoice
    let choose: (AppChoice) -> Void
    let invalidApp: () -> Void
    @State private var installedURLs: [String: URL] = [:]

    var body: some View {
        HStack(spacing: 12) {
            Group {
                if let url = installedURLs[selection.bundleID] {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                        .resizable()
                        .renderingMode(.original)
                } else {
                    Image(systemName: "app.dashed")
                        .resizable()
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 32, height: 32)
            .accessibilityHidden(true)
            Text(title)
            Spacer(minLength: 24)
            AppChoicePopup(
                title: chooserTitle, choices: choices, installedURLs: installedURLs,
                selection: selection, choose: choose, chooseOther: chooseOtherApp
            )
            .frame(width: 280, alignment: .trailing)
        }
        .frame(minHeight: 60)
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
        panel.title = chooserTitle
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
            appLabel(selection, showsIcon: false)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .menuStyle(.borderedButton)
        .accessibilityLabel(title)
    }

    private func appLabel(_ choice: AppChoice, showsIcon: Bool = true) -> some View {
        HStack(spacing: 8) {
            if showsIcon, let url = installedURLs[choice.bundleID] {
                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                    .resizable()
                    .renderingMode(.original)
                    .frame(width: 18, height: 18)
            } else if showsIcon {
                Image(systemName: "app.dashed")
                    .frame(width: 18, height: 18)
            }
            Text(installedURLs[choice.bundleID] == nil ? localized("\(choice.displayName)（未安装）") : choice.displayName)
                .lineLimit(1)
        }
    }
}
