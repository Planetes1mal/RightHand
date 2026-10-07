import AppKit
import Combine
import RightHandKit
import SwiftUI
import UniformTypeIdentifiers

struct OpenWithPage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            AppChoiceColumn(title: "终端", catalog: AppCatalog.terminals,
                            selection: model.config.openWith.terminal,
                            choose: model.setTerminal, invalidApp: model.reportUnusableApp,
                            footer: "有些终端不支持在指定文件夹打开，选了之后请右键试一下。")
            AppChoiceColumn(title: "编辑器", catalog: AppCatalog.editors,
                            selection: model.config.openWith.editor,
                            choose: model.setEditor, invalidApp: model.reportUnusableApp)
        }
    }
}

private struct AppChoiceColumn: View {
    let title: String
    let catalog: [AppChoice]
    let selection: AppChoice
    let choose: (AppChoice) -> Void
    let invalidApp: () -> Void
    var footer: String? = nil
    @State private var installedURLs: [String: URL] = [:]

    var body: some View {
        Form {
            Section {
                ForEach(choices, id: \.bundleID) { choice in
                    Button { choose(choice) } label: {
                        HStack(spacing: 8) {
                            Image(systemName: selection.bundleID == choice.bundleID ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(selection.bundleID == choice.bundleID ? Color.accentColor : .secondary)
                            if let url = installedURLs[choice.bundleID] {
                                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                                    .resizable()
                                    .frame(width: 20, height: 20)
                            } else {
                                Image(systemName: "app.dashed").frame(width: 20, height: 20)
                            }
                            Text(choice.name)
                            Spacer(minLength: 0)
                            if installedURLs[choice.bundleID] == nil {
                                Text("未安装").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .contentShape(Rectangle())
                        .padding(.vertical, 4)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(choice.name)
                    .accessibilityValue(selection.bundleID == choice.bundleID ? "已选择" : "未选择")
                }
                Button("选择其他 App…", action: chooseOtherApp)
            } header: {
                Text(title)
            } footer: {
                if let footer { Text(footer) }
            }
        }
        .formStyle(.grouped)
        .frame(maxWidth: .infinity)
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
        panel.title = "选择\(title) App"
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
