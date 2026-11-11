import AppKit
import Combine
import RightHandKit
import SwiftUI

struct TransferPane: View {
    @Environment(AppModel.self) private var model

    private var recentDestinations: [String] {
        let favorites = Set(model.config.transfer.favorites)
        return model.transferHistory.destinations.filter { !favorites.contains($0) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        SectionTitle("常用目录")
                        Spacer()
                        Button("添加…", systemImage: "plus", action: chooseFolders)
                    }
                    PaneGroup {
                        if model.config.transfer.favorites.isEmpty {
                            emptyRow("暂无常用目录")
                        } else {
                            ForEach(model.config.transfer.favorites, id: \.self) { path in
                                directoryRow(path) {
                                    Button {
                                        model.removeTransferFavorite(path)
                                    } label: {
                                        Image(systemName: "minus.circle.fill")
                                            .font(.system(size: 14))
                                            .foregroundStyle(.tertiary)
                                            .frame(width: 24, height: 24)
                                            .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .help("移除常用目录")
                                    .accessibilityLabel("移除 \(displayName(path))")
                                }
                                if path != model.config.transfer.favorites.last { Divider() }
                            }
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 10) {
                    SectionTitle("最近目录")
                    PaneGroup {
                        if recentDestinations.isEmpty {
                            emptyRow("暂无最近目录")
                        } else {
                            ForEach(recentDestinations, id: \.self) { path in
                                directoryRow(path) {
                                    Button("固定", systemImage: "pin") {
                                        model.addTransferFavorites([path])
                                    }
                                    .accessibilityLabel("固定 \(displayName(path))")
                                }
                                if path != recentDestinations.last { Divider() }
                            }
                        }
                    }
                }
            }
            .frame(width: SettingsLayout.formWidth)
            .padding(.vertical, 32)
            .frame(maxWidth: .infinity)
        }
        .onAppear(perform: model.refreshTransferSettings)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            model.refreshTransferSettings()
        }
    }

    private func directoryRow<Accessory: View>(
        _ path: String,
        @ViewBuilder accessory: () -> Accessory
    ) -> some View {
        HStack(spacing: 12) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: path))
                .resizable()
                .frame(width: 28, height: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(displayName(path))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text((path as NSString).abbreviatingWithTildeInPath)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 12)
            accessory()
        }
        .frame(minHeight: 54)
        .help(path)
    }

    private func emptyRow(_ title: String) -> some View {
        Text(title)
            .font(.callout)
            .foregroundStyle(.tertiary)
            .frame(maxWidth: .infinity, minHeight: 54)
    }

    private func displayName(_ path: String) -> String {
        FileManager.default.displayName(atPath: path)
    }

    private func chooseFolders() {
        let panel = NSOpenPanel()
        panel.title = "添加常用目录"
        panel.prompt = "添加"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.begin { response in
            guard response == .OK else { return }
            model.addTransferFavorites(panel.urls.map(\.path))
        }
    }
}
