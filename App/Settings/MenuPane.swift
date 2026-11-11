import AppKit
import RightHandKit
import SwiftUI

struct MenuPane: View {
    @Environment(AppModel.self) private var model
    @State private var editor = MenuEditorState()
    @State private var pendingAlert: MenuPaneAlert?
    @State private var showingNewGroup = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.undoManager) private var undoManager
    @State private var revealID: UUID?

    private var isReadOnly: Bool { editor.isReadOnly(using: model.config) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 16) {
                scenePicker
                Spacer(minLength: 0)
                if let scene = editor.scene {
                    Toggle("单独设置", isOn: Binding(
                        get: { model.config.menu.scenes[scene] != nil },
                        set: { setSceneEnabled($0, scene: scene) }
                    ))
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .help("关闭时沿用通用菜单")
                    .accessibilityLabel("为「\(scene.title)」单独设置菜单")
                }
            }
            .frame(height: 32)
            HStack(alignment: .top, spacing: 20) {
                menuList.frame(width: 288)
                    .disabled(isReadOnly)
                VStack(spacing: 16) {
                    detail.frame(maxWidth: .infinity)
                        .frame(height: 168)
                        .settingsSurface()
                    MenuPreview(
                        config: model.config,
                        scene: editor.scene,
                        selection: editor.selectedID.flatMap { editor.position(for: $0) },
                        items: editor.items,
                        onSelect: { target in
                            guard !isReadOnly else { return }
                            revealID = editor.select(target)
                        }
                    )
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .settingsSurface()
                }
            }
        }
        .padding(SettingsLayout.inset)
        .onAppear { editor.synchronize(using: model.config) }
        .onChange(of: model.config.menu) { _, _ in editor.synchronize(using: model.config) }
        .sheet(isPresented: $showingNewGroup) {
            NewGroupSheet(items: editor.items, config: model.config) { result in
                if editor.applyCreatedGroup(result) { save() }
            }
        }
        .alert(pendingAlert?.title ?? "", isPresented: Binding(
            get: { pendingAlert != nil },
            set: { if !$0 { pendingAlert = nil } }
        ), presenting: pendingAlert) { alert in
            Button("取消", role: .cancel) {}
            Button(alert.button, role: .destructive) { perform(alert) }
        } message: { alert in
            Text(alert.message)
        }
    }

    private var scenePicker: some View {
        Picker("场景", selection: Binding(
            get: { editor.scene },
            set: { editor.selectScene($0, using: model.config) }
        )) {
            Text("通用").tag(MenuScene?.none)
            ForEach(MenuScene.allCases, id: \.self) { scene in
                Text(scene.title).tag(Optional(scene))
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .fixedSize()
        .help("未单独设置的场景沿用通用菜单")
    }

    private var menuList: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
            List(selection: Binding(
                get: { editor.selectedID },
                set: { id in
                    guard !isReadOnly else { return }
                    if id == nil || id.flatMap({ editor.position(for: $0) }) != nil { editor.selectedID = id }
                }
            )) {
                ForEach(editor.visibleRows) { row in
                    listRow(row)
                        .tag(row.id)
                        .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                        .listRowSeparator(.hidden)
                        .moveDisabled(row.isEmptyHint)
                }
                .onMove { source, destination in
                    let rows = editor.visibleRows
                    guard let index = source.first, rows.indices.contains(index), !isReadOnly else { return }
                    if editor.drag(rows[index].nodeID, destination: destination) { save() }
                }
            }
            .listStyle(.inset)
            .environment(\.defaultMinListRowHeight, 30)
            .scrollContentBackground(.hidden)
            .onDeleteCommand { removeSelected() }
            .accessibilityLabel("菜单项")
            .onChange(of: revealID) { _, id in
                // 从预览点过来的项可能在列表可见范围之外。
                if let id { proxy.scrollTo(id, anchor: .center) }
                revealID = nil
            }
            }
            Divider()
            buttonBar.frame(height: 34)
        }
        .settingsSurface()
    }

    @ViewBuilder private func listRow(_ row: MenuEditorRow) -> some View {
        if row.isEmptyHint {
            HStack(spacing: 6) {
                Menu {
                    addMenuContent(after: row.nodeID)
                } label: {
                    Label("添加菜单项", systemImage: "plus")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .simultaneousGesture(TapGesture().onEnded { editor.selectedID = row.nodeID })
            }
            .padding(.leading, 20)
            .frame(height: 30)
        } else if let info = editor.info(for: row.nodeID, using: model.config) {
            HStack(spacing: 4) {
                if row.position?.child != nil { Color.clear.frame(width: 14) }
                if let groupID = row.item.groupID {
                    Button {
                        withAnimation(reduceMotion ? nil : SettingsLayout.motion) { editor.toggleExpanded(row.nodeID) }
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .rotationEffect(.degrees(editor.expandedGroupIDs.contains(groupID) ? 90 : 0))
                            .frame(width: 12, height: 20)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(editor.expandedGroupIDs.contains(groupID) ? localized("收起「\(info.title)」") : localized("展开「\(info.title)」"))
                } else {
                    Color.clear.frame(width: 12)
                }
                if row.item.kind == .separator {
                    Rectangle().fill(Color(nsColor: .separatorColor)).frame(height: 1)
                    Text("分隔线").font(.caption).foregroundStyle(.tertiary)
                    Rectangle().fill(Color(nsColor: .separatorColor)).frame(height: 1)
                } else {
                    if let checkState = info.checkState {
                        MenuCheckbox(state: checkState, label: localized("显示「\(info.title)」")) {
                            if editor.toggle(row.nodeID) { save() }
                        }
                        .fixedSize()
                    }
                    if !info.symbol.isEmpty {
                        Image(systemName: info.symbol)
                            .font(.system(size: 12))
                            .frame(width: 18)
                            .foregroundStyle(info.checkState == .off ? .secondary : .primary)
                    }
                    Text(info.title)
                        .font(.system(size: 13, weight: row.item.isGroup ? .medium : .regular))
                        .foregroundStyle(info.checkState == .off ? .secondary : .primary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    if info.sceneWarning != nil {
                        Image(systemName: "exclamationmark.circle")
                            .foregroundStyle(.orange)
                            .help(info.sceneWarning ?? "")
                            .accessibilityLabel(info.sceneWarning ?? "")
                    } else if info.isEmptyGroup, let groupID = row.item.groupID, !editor.expandedGroupIDs.contains(groupID) {
                        Text("空")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(.quaternary, in: Capsule())
                    }
                }
            }
            .padding(.horizontal, 2)
            .frame(height: 30)
            .contentShape(Rectangle())
            .contextMenu {
                Button("上移") { if editor.move(row.nodeID, direction: .up) { save() } }
                    .disabled(!info.canMoveUp)
                Button("下移") { if editor.move(row.nodeID, direction: .down) { save() } }
                    .disabled(!info.canMoveDown)
                Button("从菜单中移除") { if editor.remove(row.nodeID) { save() } }
            }
        }
    }

    private var buttonBar: some View {
        HStack(spacing: 0) {
            Menu {
                addMenuContent(after: editor.selectedID)
            } label: {
                Image(systemName: "plus").frame(width: 32, height: 30)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("添加菜单项")
            Divider().frame(height: 16)
            Button { removeSelected() } label: {
                Image(systemName: "minus").frame(width: 32, height: 30)
            }
            .buttonStyle(.plain)
            .disabled(editor.selectedID == nil)
            .accessibilityLabel("移除所选菜单项")
            Divider().frame(height: 16)
            Menu {
                Button("全部展开") { editor.expandAll() }
                Button("全部收起") { editor.collapseAll() }
                Divider()
                Button("恢复默认菜单…") { pendingAlert = .reset(editor.scene) }
            } label: {
                Image(systemName: "ellipsis").frame(width: 32, height: 30)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("更多操作")
            Spacer(minLength: 0)
            Text("\(MenuEditing.topLevelCount(in: editor.items)) 项")
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .padding(.trailing, 12)
                .help("一级菜单项数量")
        }
    }

    @ViewBuilder private func addMenuContent(after id: UUID?) -> some View {
        Text(MenuEditing.addDestinationDescription(selection: id.flatMap { editor.position(for: $0) }, in: editor.items, using: model.config))
            .foregroundStyle(.secondary)
        Button("新建分组…") { showingNewGroup = true }
        Button("分隔线") { if editor.add(.separator, after: id, using: model.config) { save() } }
        Divider()
        let sections = MenuEditing.addCandidates(in: editor.items, using: model.config)
        if sections.isEmpty {
            Text("所有菜单项都已经在这份菜单里了。")
        } else {
            ForEach(sections, id: \.title) { section in
                Section(section.title) {
                    ForEach(Array(section.candidates.enumerated()), id: \.offset) { _, candidate in
                        Button {
                            if editor.add(candidate.kind, after: id, using: model.config) { save() }
                        } label: {
                            if candidate.symbol.isEmpty { Text(candidate.title) }
                            else { Label(candidate.title, systemImage: candidate.symbol) }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder private var detail: some View {
        if isReadOnly {
            emptyDetail(localized("沿用通用菜单"), symbol: "link")
        } else if let selectedID = editor.selectedID {
            MenuItemDetail(editor: editor, config: model.config, onChange: { save() },
                           onTextChange: { save(undoable: false) })
                .id(selectedID)
                .padding(16)
        } else {
            emptyDetail(localized("选择菜单项"), symbol: "cursorarrow")
        }
    }

    private func emptyDetail(_ title: String, symbol: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: symbol).font(.system(size: 20, weight: .light))
            Text(title).font(.callout)
        }
        .foregroundStyle(.tertiary)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// 结构上的改动（移除、移动、开关、添加、换图标）可以用 ⌘Z 撤销；标题的输入由输入框自己撤销。
    private func save(undoable: Bool = true) {
        let scene = editor.scene
        let before = scene.map { model.config.menu.items(for: $0) } ?? model.config.menu.items
        let after = editor.items
        model.setMenuItems(after, scene: scene)
        if undoable, before != after {
            Self.registerUndo(undoManager, model: model, restoring: before, replacing: after, scene: scene)
        }
    }

    private static func registerUndo(_ undoManager: UndoManager?, model: AppModel,
                                     restoring items: [MenuItemConfig], replacing current: [MenuItemConfig],
                                     scene: MenuScene?) {
        guard let undoManager else { return }
        undoManager.registerUndo(withTarget: model) { model in
            // 这个场景已经改回沿用通用菜单时，没有可以恢复的菜单。
            if let scene, model.config.menu.scenes[scene] == nil { return }
            model.setMenuItems(items, scene: scene)
            registerUndo(undoManager, model: model, restoring: current, replacing: items, scene: scene)
        }
        undoManager.setActionName(localized("修改菜单"))
    }

    private func removeSelected() {
        guard !isReadOnly, let id = editor.selectedID else { return }
        if editor.remove(id) { save() }
    }

    private func setSceneEnabled(_ enabled: Bool, scene: MenuScene) {
        if !enabled, ConfigEditing.needsDiscardConfirmation(for: scene, in: model.config) {
            pendingAlert = .inherit(scene)
        } else {
            model.setMenuSceneEnabled(enabled, scene: scene)
            editor.selectedID = nil
            editor.synchronize(using: model.config)
        }
    }

    private func perform(_ alert: MenuPaneAlert) {
        switch alert {
        case .reset(let scene): model.resetMenu(scene: scene)
        case .inherit(let scene): model.setMenuSceneEnabled(false, scene: scene)
        }
        editor.selectedID = nil
        editor.synchronize(using: model.config)
    }
}

private enum MenuPaneAlert {
    case reset(MenuScene?)
    case inherit(MenuScene)

    var title: String {
        switch self {
        case .reset(nil): localized("恢复默认菜单？")
        case .reset(let scene?): localized("把「\(scene.title)」的菜单恢复默认？")
        case .inherit(let scene): localized("让「\(scene.title)」改回沿用通用菜单？")
        }
    }

    var message: String {
        switch self {
        case .reset(nil): localized("通用菜单会回到默认的样子。自建分组、改过的标题和图标都会去掉。")
        case .reset(let scene?): localized("「\(scene.title)」的菜单会回到默认的样子。自建分组、改过的标题和图标都会去掉。")
        case .inherit(let scene): localized("「\(scene.title)」单独做的修改会去掉。")
        }
    }

    var button: String {
        switch self {
        case .reset: localized("恢复默认")
        case .inherit: localized("改回通用菜单")
        }
    }
}
