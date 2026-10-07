import RightHandKit
import SwiftUI

/// 分隔线可重复，每一行的标识与内容分开保存。
struct EditorRow: Identifiable {
    let id = UUID()
    var item: MenuItemConfig
}

struct MenuEditorPage: View {
    @Environment(AppModel.self) private var model
    @State private var rows: [EditorRow] = []
    @State private var confirmingReset = false

    var body: some View {
        GeometryReader { geometry in
            Form {
                HStack(alignment: .top, spacing: 20) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("一级菜单").font(.headline)
                        List {
                            ForEach(rows) { row in
                                editorRow(row)
                                    .contextMenu {
                                        Button("上移") { move(row.id, by: -1) }
                                            .disabled(rows.first?.id == row.id)
                                        Button("下移") { move(row.id, by: 1) }
                                            .disabled(rows.last?.id == row.id)
                                        Button("从菜单中移除") {
                                            rows.removeAll { $0.id == row.id }
                                            save()
                                        }
                                    }
                            }
                            .onMove { source, destination in
                                rows.move(fromOffsets: source, toOffset: destination)
                                save()
                            }
                        }
                        .listStyle(.plain)
                        .frame(height: max(300, geometry.size.height - 150))
                        HStack {
                            Menu("添加…") {
                                ForEach(Array(model.config.menu.addableKinds.enumerated()), id: \.offset) { _, kind in
                                    Button { add(kind) } label: { itemLabel(kind) }
                                }
                                Divider()
                                Button("分隔线") { add(.separator) }
                            }
                            Button("恢复默认") { confirmingReset = true }
                        }
                    }
                    .frame(minWidth: 0, maxWidth: .infinity)
                    Divider()
                    MenuPreview(config: model.config)
                        .frame(minWidth: 0, maxWidth: .infinity, alignment: .topLeading)
                }
            }
            .formStyle(.grouped)
        }
        .onAppear { synchronizeRows() }
        .onChange(of: model.config.menu.items) { _, _ in synchronizeRows() }
        .confirmationDialog("恢复默认菜单？", isPresented: $confirmingReset, titleVisibility: .visible) {
            Button("恢复默认", role: .destructive) { model.resetMenu() }
            Button("取消", role: .cancel) {}
        } message: {
            Text("当前的排序、显示开关和添加的项目会被默认菜单替换。")
        }
    }

    @ViewBuilder private func editorRow(_ row: EditorRow) -> some View {
        if row.item.kind == .separator {
            HStack {
                Text("分隔线").foregroundStyle(.secondary)
                Rectangle().fill(.quaternary).frame(height: 1)
            }
                .padding(.vertical, 6)
        } else {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    itemLabel(row.item)
                    if row.item.isGroup {
                        Text(row.item.children.filter { $0.kind != .separator }.map { $0.title(using: model.config, parentGroup: builtinGroup(row.item)) }.joined(separator: "、"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
                Toggle("显示", isOn: Binding(
                    get: { row.item.isGroup ? row.item.children.contains { $0.kind != .separator && $0.enabled } : row.item.enabled },
                    set: { setEnabled($0, for: row.id) }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)
                .accessibilityLabel("显示\(row.item.title(using: model.config))")
            }
            .padding(.vertical, 4)
        }
    }

    @ViewBuilder private func itemLabel(_ item: MenuItemConfig) -> some View {
        let title = item.title(using: model.config)
        if item.resolvedSymbol.isEmpty { Text(title) }
        else { Label(title, systemImage: item.resolvedSymbol) }
    }

    @ViewBuilder private func itemLabel(_ kind: MenuItemConfig.Kind) -> some View {
        switch kind {
        case .action(let action):
            if action.symbol.isEmpty {
                Text(action.fullTitle(using: model.config))
            } else {
                Label(action.fullTitle(using: model.config), systemImage: action.symbol)
            }
        case .group(let group):
            Label("\(group.title) ▸", systemImage: group.symbol)
        case .customGroup:
            Text("未命名分组")
        case .separator:
            Text("分隔线")
        }
    }

    private func builtinGroup(_ item: MenuItemConfig) -> MenuGroup? {
        if case .group(let group) = item.kind { return group }
        return nil
    }

    private func add(_ kind: MenuItemConfig.Kind) {
        rows.append(EditorRow(item: MenuItemConfig(kind: kind)))
        save()
    }

    private func setEnabled(_ enabled: Bool, for id: UUID) {
        guard let index = rows.firstIndex(where: { $0.id == id }) else { return }
        if rows[index].item.isGroup {
            for child in rows[index].item.children.indices where rows[index].item.children[child].kind != .separator {
                rows[index].item.children[child].enabled = enabled
            }
        } else {
            rows[index].item.enabled = enabled
        }
        save()
    }

    private func move(_ id: UUID, by offset: Int) {
        guard let index = rows.firstIndex(where: { $0.id == id }), rows.indices.contains(index + offset) else { return }
        rows.swapAt(index, index + offset)
        save()
    }

    private func save() { model.setMenuItems(rows.map(\.item)) }

    private func synchronizeRows() {
        // 自己保存的改动保留行 ID；外部配置更新和恢复默认才重建行。
        if rows.map(\.item) != model.config.menu.items {
            rows = model.config.menu.items.map { EditorRow(item: $0) }
        }
    }
}
