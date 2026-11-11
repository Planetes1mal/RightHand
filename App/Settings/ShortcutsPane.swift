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
            id: ShortcutRow.quickMenuID, action: nil, title: localized("呼出右手菜单"),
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
                shortcutList
                Divider()
                buttonBar
            }
            .settingsSurface()
            .accessibilityElement(children: .contain)
            .accessibilityLabel("快捷键")

            if let recordingHint {
                hint(recordingHint, warning: true)
            } else if let pendingAction {
                hint(localized("按下「\(pendingAction.fullTitle(using: model.config))」的快捷键。"), warning: false)
            }
            permissions
            Spacer(minLength: 0)
        }
        .frame(width: SettingsLayout.formWidth)
        .padding(.vertical, 32)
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

    private var shortcutList: some View {
        ScrollViewReader { proxy in
            List(selection: $selectedID) {
                ForEach(rows) { row in
                    shortcutRow(row)
                        .tag(row.id)
                        .listRowInsets(EdgeInsets(top: 0, leading: 8, bottom: 0, trailing: 6))
                        .listRowSeparator(.hidden)
                }
            }
            .listStyle(.inset)
            .environment(\.defaultMinListRowHeight, 40)
            .scrollContentBackground(.hidden)
            .frame(height: min(CGFloat(rows.count) * 40 + 20, 352))
            .onChange(of: pendingAction) { _, action in
                if let action { proxy.scrollTo(action.id, anchor: .bottom) }
            }
        }
    }

    private func shortcutRow(_ row: ShortcutRow) -> some View {
        HStack(spacing: 8) {
            MenuCheckbox(state: row.enabled ? .on : .off, label: localized("启用「\(row.title)」的快捷键")) {
                selectedID = row.id
                if row.isPending {
                    cancelPending()
                } else if let action = row.action {
                    model.setFormatShortcutEnabled(!row.enabled, for: action)
                } else {
                    model.setQuickMenuEnabled(!row.enabled)
                }
            }
            .fixedSize()
            .padding(.trailing, 6)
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
            .fixedSize()
            .accessibilityLabel("录制「\(row.title)」的快捷键")
            .simultaneousGesture(TapGesture().onEnded { selectedID = row.id })
        }
        .frame(minHeight: 40)
    }

    private var buttonBar: some View {
        HStack(spacing: 0) {
            Menu {
                if availableActions.isEmpty {
                    Text("所有格式已添加")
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
                Label("添加快捷键", systemImage: "plus")
                    .padding(.horizontal, 8)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .controlSize(.small)
            .fixedSize()
            .accessibilityLabel("给复制格式加快捷键")
            Spacer(minLength: 16)
            Button(action: removeSelected) {
                Image(systemName: "minus").frame(width: 28, height: 28)
            }
            .buttonStyle(.borderless)
            .disabled(selectedID == nil || selectedID == ShortcutRow.quickMenuID)
            .accessibilityLabel("移除所选快捷键")
            .help("移除所选快捷键")
        }
        .padding(.horizontal, 8)
        .frame(height: 40)
    }

    private var permissions: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("仅在访达位于前台时生效。")
                .foregroundStyle(.secondary)
            if !hasPermissions {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Text("请检查辅助功能与控制访达权限。")
                    Spacer(minLength: 8)
                    Button("设置权限…", action: showPermissions)
                }
            }
        }
        .font(.callout)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 4)
    }

    private func hint(_ message: String, warning: Bool) -> some View {
        InlineNote(text: message, tone: warning ? .warning : .prompt)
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
