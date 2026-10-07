import RightHandKit
import SwiftUI

struct ShortcutsPane: View {
    @Environment(AppModel.self) private var model
    let showPermissions: () -> Void
    @State private var selectedID: String? = ShortcutRow.quickMenuID
    @State private var pendingAction: MenuAction?
    @State private var recordingHint: String?

    private var rows: [ShortcutRow] {
        var result = [ShortcutRow(
            id: ShortcutRow.quickMenuID, action: nil, title: "呼出右手菜单",
            enabled: model.config.quickMenu.enabled, hotKey: model.config.quickMenu.hotKey
        )]
        result += model.config.shortcuts.map { shortcut in
            ShortcutRow(id: shortcut.action.id, action: shortcut.action,
                        title: shortcut.action.fullTitle(using: model.config),
                        enabled: shortcut.enabled, hotKey: shortcut.hotKey)
        }
        if let pendingAction {
            result.append(ShortcutRow(id: pendingAction.id, action: pendingAction,
                                      title: pendingAction.fullTitle(using: model.config),
                                      enabled: true, hotKey: nil, isPending: true))
        }
        return result
    }

    private var availableActions: [MenuAction] {
        let assigned = Set(model.config.shortcuts.map(\.action))
        let all = PathFormat.allCases.map(MenuAction.copyPathAs)
            + model.config.copyPath.customFormats.map { MenuAction.copyCustom($0.id) }
        return all.filter { !assigned.contains($0) && $0 != pendingAction }
    }

    private var hasPermissions: Bool {
        model.accessibilityRowStatus.isOK && model.finderAutomationRowStatus.isOK
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(spacing: 0) {
                tableHeader
                Divider()
                shortcutList
                Divider()
                buttonBar
            }
            .background(Color(nsColor: .controlBackgroundColor))
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(nsColor: .separatorColor), lineWidth: 1))
            .accessibilityElement(children: .contain)
            .accessibilityLabel("快捷键")

            if let recordingHint {
                hint(recordingHint, warning: true)
            } else if let pendingAction {
                hint("已加上「\(pendingAction.fullTitle(using: model.config))」，现在按下想用的快捷键。", warning: false)
            }
            permissions
            Spacer(minLength: 0)
        }
        .controlSize(.small)
        .frame(width: 548)
        .padding(.vertical, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onChange(of: model.config.shortcuts) { _, _ in
            if let selectedID, !rows.contains(where: { $0.id == selectedID }) {
                self.selectedID = ShortcutRow.quickMenuID
            }
        }
        .onDisappear {
            cancelPending()
            recordingHint = nil
        }
    }

    private var tableHeader: some View {
        HStack(spacing: 8) {
            Text("启用").frame(width: 30, alignment: .leading)
            Text("动作").frame(maxWidth: .infinity, alignment: .leading)
            Text("快捷键").frame(width: 150, alignment: .leading)
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 12)
        .frame(height: 26)
        .background(.quaternary.opacity(0.45))
    }

    private var shortcutList: some View {
        ScrollViewReader { proxy in
            List(selection: $selectedID) {
                ForEach(rows) { row in
                    shortcutRow(row)
                        .tag(row.id)
                        .listRowInsets(EdgeInsets(top: 0, leading: 12, bottom: 0, trailing: 12))
                }
            }
            .listStyle(.plain)
            .environment(\.defaultMinListRowHeight, 32)
            .frame(height: 232)
            .onChange(of: pendingAction) { _, action in
                if let action { proxy.scrollTo(action.id, anchor: .bottom) }
            }
        }
    }

    private func shortcutRow(_ row: ShortcutRow) -> some View {
        HStack(spacing: 8) {
            MenuCheckbox(state: row.enabled ? .on : .off, label: "启用「\(row.title)」的快捷键") {
                selectedID = row.id
                if row.isPending {
                    cancelPending()
                } else if let action = row.action {
                    model.setFormatShortcutEnabled(!row.enabled, for: action)
                } else {
                    model.setQuickMenuEnabled(!row.enabled)
                }
            }
            .frame(width: 30, height: 14, alignment: .leading)
            Text(row.title)
                .foregroundStyle(row.enabled ? Color.primary : Color.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            HotKeyRecorder(
                hotKey: row.hotKey, action: row.action, config: model.config,
                startAutomatically: row.isPending,
                onChange: { hotKey in save(hotKey, for: row) },
                onCancel: { if row.isPending && pendingAction == row.action { cancelPending() } },
                onHint: { recordingHint = $0 }
            )
            .frame(width: 150, alignment: .leading)
            .accessibilityLabel("录制「\(row.title)」的快捷键")
            .simultaneousGesture(TapGesture().onEnded { selectedID = row.id })
        }
        .frame(minHeight: 32)
    }

    private var buttonBar: some View {
        HStack(spacing: 0) {
            Menu {
                Text("给这个复制格式加快捷键")
                if availableActions.isEmpty {
                    Text("每个复制格式都有快捷键了。")
                } else {
                    ForEach(availableActions, id: \.id) { action in
                        Button(action.fullTitle(using: model.config)) {
                            recordingHint = nil
                            pendingAction = action
                            selectedID = action.id
                        }
                    }
                }
            } label: {
                Image(systemName: "plus").frame(width: 30, height: 24)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("给复制格式加快捷键")
            Divider().frame(height: 24)
            Button(action: removeSelected) {
                Image(systemName: "minus").frame(width: 30, height: 24)
            }
            .buttonStyle(.plain)
            .disabled(selectedID == nil || selectedID == ShortcutRow.quickMenuID)
            .accessibilityLabel("删掉所选的快捷键")
            Divider().frame(height: 24)
            Spacer(minLength: 8)
            Text("点快捷键那一格就能重新录制")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.trailing, 10)
        }
        .frame(height: 24)
        .background(.quaternary.opacity(0.45))
    }

    private var permissions: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("快捷键只在访达位于前台时有效，在别的 App 里按同样的键不受影响。")
                .foregroundStyle(.secondary)
            if hasPermissions {
                Text("快捷键要用到辅助功能和控制访达两项权限，现在都已授权，可以在「高级」里查看。")
                    .foregroundStyle(.secondary)
            } else {
                Text("快捷键要用到辅助功能和控制访达两项权限，现在还没有全部授权。")
                    .foregroundStyle(.orange)
                Button("去「高级」授权…", action: showPermissions)
            }
        }
        .font(.callout)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 4)
    }

    private func hint(_ message: String, warning: Bool) -> some View {
        Text(message)
            .font(.callout)
            .fixedSize(horizontal: false, vertical: true)
            .foregroundStyle(warning ? Color.orange : Color.accentColor)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background((warning ? Color.orange : Color.accentColor).opacity(0.1), in: RoundedRectangle(cornerRadius: 6))
    }

    private func save(_ hotKey: HotKey, for row: ShortcutRow) {
        // 录制成功后才把临时行写进共享配置，两个窗格随同一份配置刷新。
        pendingAction = nil
        if let action = row.action { model.setFormatShortcut(hotKey, for: action) }
        else { model.setQuickMenuHotKey(hotKey) }
        selectedID = row.id
        recordingHint = nil
    }

    private func cancelPending() {
        guard let pendingAction else { return }
        if selectedID == pendingAction.id { selectedID = ShortcutRow.quickMenuID }
        self.pendingAction = nil
        recordingHint = nil
    }

    private func removeSelected() {
        guard let selectedID, selectedID != ShortcutRow.quickMenuID else { return }
        if pendingAction?.id == selectedID {
            cancelPending()
        } else if let action = model.config.shortcuts.first(where: { $0.action.id == selectedID })?.action {
            model.setFormatShortcut(nil, for: action)
        }
        self.selectedID = ShortcutRow.quickMenuID
        recordingHint = nil
    }
}

private struct ShortcutRow: Identifiable {
    static let quickMenuID = "quickMenu"
    let id: String
    let action: MenuAction?
    let title: String
    let enabled: Bool
    let hotKey: HotKey?
    var isPending = false
}
