import RightHandKit
import SwiftUI

struct MenuItemDetail: View {
    let editor: MenuEditorState
    let config: RightHandConfig
    let onChange: () -> Void
    @State private var titleText = ""
    @State private var showingSymbolPicker = false
    @FocusState private var titleFocused: Bool

    var body: some View {
        if let id = editor.selectedID,
           let item = editor.item(for: id),
           let info = editor.info(for: id, using: config) {
            VStack(alignment: .leading, spacing: 8) {
                heading(id: id, info: info)
                if item.kind != .separator {
                    titleRow(id: id, item: item, info: info)
                }
                controls(id: id, item: item, info: info)
                note(item: item, info: info)
                Spacer(minLength: 0)
            }
            .onAppear { titleText = item.title ?? "" }
            .onChange(of: item.title) { _, value in
                if !titleFocused { titleText = value ?? "" }
            }
            .onChange(of: titleFocused) { _, focused in
                if !focused { titleText = editor.item(for: id)?.title ?? "" }
            }
        }
    }

    private func heading(id: UUID, info: MenuItemInfo) -> some View {
        HStack(spacing: 10) {
            if !info.symbol.isEmpty {
                Image(systemName: info.symbol)
                    .font(.system(size: 18))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 28, height: 28)
                    .background(Color.accentColor.opacity(0.10), in: RoundedRectangle(cornerRadius: 6))
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(info.title)
                    .font(.headline)
                    .lineLimit(1)
                Text(info.detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 2) {
                Button {
                    if editor.move(id, direction: .up) { onChange() }
                } label: {
                    Image(systemName: "arrow.up").frame(width: 24, height: 24)
                }
                .disabled(!info.canMoveUp)
                .accessibilityLabel("上移")
                .help("上移")
                Button {
                    if editor.move(id, direction: .down) { onChange() }
                } label: {
                    Image(systemName: "arrow.down").frame(width: 24, height: 24)
                }
                .disabled(!info.canMoveDown)
                .accessibilityLabel("下移")
                .help("下移")
            }
            .buttonStyle(.borderless)
        }
        .frame(height: 30)
    }

    private func titleRow(id: UUID, item: MenuItemConfig, info: MenuItemInfo) -> some View {
        HStack(spacing: 8) {
            fieldLabel("标题")
            TextField(info.defaultTitle, text: Binding(
                get: { titleText },
                set: { value in
                    // 先更新输入状态；保存后的模型刷新不重建文本框或改动光标。
                    titleText = value
                    if editor.changeTitle(value, for: id, using: config) { onChange() }
                }
            ))
            .textFieldStyle(.roundedBorder)
            .focused($titleFocused)
            .accessibilityLabel("标题")
            if item.title != nil, !isCustomGroup(item) {
                Button("恢复默认") {
                    titleText = ""
                    if editor.changeTitle("", for: id, using: config) { onChange() }
                }
                .buttonStyle(.borderless)
                .foregroundStyle(Color.accentColor)
            }
        }
        .controlSize(.small)
        .frame(height: 24)
    }

    private func controls(id: UUID, item: MenuItemConfig, info: MenuItemInfo) -> some View {
        HStack(spacing: 8) {
            if item.kind != .separator {
                fieldLabel("图标")
                Button { showingSymbolPicker = true } label: {
                    HStack(spacing: 5) {
                        if !info.symbol.isEmpty { Image(systemName: info.symbol) }
                        Text(info.symbol.isEmpty ? "添加图标…" : "更换…")
                    }
                }
                .popover(isPresented: $showingSymbolPicker) {
                    SymbolPicker(currentSymbol: info.symbol) { symbol in
                        if editor.changeSymbol(symbol, for: id) { onChange() }
                    }
                }
            }
            if !item.isGroup {
                fieldLabel("位置")
                    .padding(.leading, item.kind == .separator ? 0 : 12)
                Picker("位置", selection: Binding(
                    get: { info.location },
                    set: { location in
                        if editor.relocate(id, to: location) { onChange() }
                    }
                )) {
                    ForEach(MenuEditing.locationOptions(in: editor.items, using: config), id: \.location) { option in
                        Text(option.title).tag(option.location)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(width: 160)
            }
            Spacer(minLength: 0)
        }
        .controlSize(.small)
        .frame(height: 24)
    }

    @ViewBuilder private func note(item: MenuItemConfig, info: MenuItemInfo) -> some View {
        if let warning = info.sceneWarning {
            Text(warning)
                .font(.caption)
                .foregroundStyle(.orange)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 6))
        } else if info.isCopyFormat {
            Text("复制出来的内容和快捷键，在「复制路径」窗格里设置。")
                .font(.caption)
                .foregroundStyle(.secondary)
        } else if item.isGroup {
            Text("分组的复选框会一次打开或关掉里面所有的菜单项。")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func fieldLabel(_ title: String) -> some View {
        Text(title)
            .font(.callout)
            .foregroundStyle(.secondary)
            .frame(width: 32, alignment: .leading)
    }

    private func isCustomGroup(_ item: MenuItemConfig) -> Bool {
        if case .customGroup = item.kind { true } else { false }
    }
}
