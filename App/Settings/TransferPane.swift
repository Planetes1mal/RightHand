import AppKit
import Combine
import RightHandKit
import SwiftUI

struct TransferPane: View {
    @Environment(AppModel.self) private var model

    @State private var selectedFavorite: String?
    @State private var missing: Set<String> = []
    @State private var dropTargeted = false

    private static let rowHeight: CGFloat = 54
    private var favorites: [String] { model.config.transfer.favorites }

    private var recentDestinations: [String] {
        let favorites = Set(model.config.transfer.favorites)
        return model.transferHistory.destinations.filter { !favorites.contains($0) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        SectionTitle(localized("常用目录"))
                        Spacer()
                        if favorites.count > 1 {
                            ControlGroup {
                                Button("上移", systemImage: "arrow.up") { moveSelected(by: -1) }
                                    .keyboardShortcut(.upArrow, modifiers: .command)
                                    .disabled(!canMoveSelected(by: -1))
                                    .help("上移所选目录（⌘↑）")
                                Button("下移", systemImage: "arrow.down") { moveSelected(by: 1) }
                                    .keyboardShortcut(.downArrow, modifiers: .command)
                                    .disabled(!canMoveSelected(by: 1))
                                    .help("下移所选目录（⌘↓）")
                            }
                            .labelStyle(.iconOnly)
                            .fixedSize()
                        }
                        Button("添加…", systemImage: "plus", action: chooseFolders)
                    }
                    Group {
                        if favorites.isEmpty {
                            PaneGroup { emptyRow(localized("暂无常用目录")) }
                        } else {
                            favoriteList
                        }
                    }
                    .overlay {
                        if dropTargeted {
                            RoundedRectangle(cornerRadius: SettingsLayout.groupRadius, style: .continuous)
                                .strokeBorder(Color.accentColor, lineWidth: 2)
                        }
                    }
                    // 从访达拖文件夹进来；落在列表的行之间时由列表自己按位置插入。
                    .dropDestination(for: URL.self) { urls, _ in
                        addDropped(urls, at: favorites.count)
                    } isTargeted: { dropTargeted = $0 }
                }
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        SectionTitle(localized("最近目录"))
                        Spacer()
                        if !recentDestinations.isEmpty {
                            Button("清除", action: model.clearTransferHistory)
                        }
                    }
                    PaneGroup {
                        if recentDestinations.isEmpty {
                            emptyRow(localized("暂无最近目录"))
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
        .onAppear {
            model.refreshTransferSettings()
            refreshMissing()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            model.refreshTransferSettings()
            refreshMissing()
        }
        .onChange(of: favorites + recentDestinations) { _, _ in refreshMissing() }
    }

    /// 文件夹被删或磁盘没连接时，「移动到」「复制到」会失败，先在这里标出来。
    private func refreshMissing() {
        missing = Set((favorites + recentDestinations).filter { path in
            var isDirectory: ObjCBool = false
            return !FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) || !isDirectory.boolValue
        })
    }

    private func addDropped(_ urls: [URL], at index: Int) -> Bool {
        let folders = urls.filter { url in
            var isDirectory: ObjCBool = false
            return url.isFileURL && FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) && isDirectory.boolValue
        }
        guard !folders.isEmpty else { return false }
        model.insertTransferFavorites(folders.map(\.path), at: index)
        return true
    }

    /// 顺序就是「移动到」「复制到」子菜单里的顺序：拖动整行，或选中后用标题旁的箭头调整。
    private var favoriteList: some View {
        List(selection: $selectedFavorite) {
            ForEach(favorites, id: \.self) { path in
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
                .tag(path)
                .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                .listRowSeparator(.hidden)
                .contextMenu {
                    Button("上移") { move(path, by: -1) }.disabled(path == favorites.first)
                    Button("下移") { move(path, by: 1) }.disabled(path == favorites.last)
                    Divider()
                    Button("移除") { model.removeTransferFavorite(path) }
                }
                .accessibilityAction(named: "上移") { move(path, by: -1) }
                .accessibilityAction(named: "下移") { move(path, by: 1) }
            }
            .onMove { source, destination in
                guard let from = source.first, favorites.indices.contains(from) else { return }
                // 落点按移动前的列表给出，往下拖时要减去被移走的那一行。
                model.moveTransferFavorite(favorites[from], to: destination > from ? destination - 1 : destination)
            }
            .dropDestination(for: URL.self) { urls, index in
                _ = addDropped(urls, at: index)
            }
        }
        .listStyle(.inset)
        .scrollContentBackground(.hidden)
        .scrollDisabled(true)
        .environment(\.defaultMinListRowHeight, Self.rowHeight)
        .frame(height: CGFloat(favorites.count) * Self.rowHeight + 20)
        .settingsSurface()
        .accessibilityLabel("常用目录")
        .onChange(of: favorites) { _, paths in
            if let selectedFavorite, !paths.contains(selectedFavorite) { self.selectedFavorite = nil }
        }
    }

    private func canMoveSelected(by offset: Int) -> Bool {
        guard let selectedFavorite, let index = favorites.firstIndex(of: selectedFavorite) else { return false }
        return favorites.indices.contains(index + offset)
    }

    private func moveSelected(by offset: Int) {
        if let selectedFavorite { move(selectedFavorite, by: offset) }
    }

    private func move(_ path: String, by offset: Int) {
        guard let index = favorites.firstIndex(of: path), favorites.indices.contains(index + offset) else { return }
        model.moveTransferFavorite(path, to: index + offset)
        selectedFavorite = path
    }

    private func directoryRow<Accessory: View>(
        _ path: String,
        @ViewBuilder accessory: () -> Accessory
    ) -> some View {
        HStack(spacing: 12) {
            let isMissing = missing.contains(path)
            Group {
                if isMissing {
                    Image(systemName: "questionmark.folder")
                        .font(.system(size: 20))
                        .foregroundStyle(.secondary)
                } else {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: path)).resizable()
                }
            }
            .frame(width: 28, height: 28)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(displayName(path))
                    .foregroundStyle(isMissing ? .secondary : .primary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text((path as NSString).abbreviatingWithTildeInPath)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 12)
            if isMissing {
                Label("找不到", systemImage: "exclamationmark.triangle.fill")
                    .labelStyle(MissingTagStyle())
                    .help("文件夹已被删除或移走，或者所在的磁盘没有连接")
            }
            accessory()
        }
        .frame(minHeight: Self.rowHeight)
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
        panel.title = localized("添加常用目录")
        panel.prompt = localized("添加")
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.begin { response in
            guard response == .OK else { return }
            model.addTransferFavorites(panel.urls.map(\.path))
        }
    }
}

/// 橙色只落在图标上，文字保持次要文字颜色。
private struct MissingTagStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.icon.foregroundStyle(.orange)
            configuration.title.foregroundStyle(.secondary)
        }
        .font(.caption)
        .padding(.horizontal, 7)
        .frame(height: 20)
        .background(.quaternary, in: Capsule())
    }
}
