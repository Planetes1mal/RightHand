import AppKit
import RightHandKit
import SwiftUI

struct MenuPane: View {
    @Environment(AppModel.self) private var model
    @State private var editor = MenuEditorState()
    @State private var pendingAlert: MenuPaneAlert?
    @State private var showingNewGroup = false

    private var isReadOnly: Bool { editor.isReadOnly(using: model.config) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            scenePicker.frame(height: 24)
            sceneDescription.padding(.top, 8).frame(height: 27)
            HStack(alignment: .top, spacing: 16) {
                menuList.frame(width: 300, height: 449)
                    .disabled(isReadOnly)
                    .opacity(isReadOnly ? 0.55 : 1)
                VStack(spacing: 10) {
                    detail.frame(width: 504, height: 150)
                        .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 10))
                    MenuPreview(
                        config: model.config,
                        scene: editor.scene,
                        selection: editor.selectedID.flatMap { editor.position(for: $0) },
                        items: editor.items
                    )
                        .frame(width: 504, height: 289)
                        .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 10))
                }
            }
            .padding(.top, 10)
            Spacer(minLength: 0)
        }
        .padding(.top, 14)
        .padding(.bottom, 16)
        .padding(.horizontal, 20)
        .frame(width: 860, height: 540, alignment: .topLeading)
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
        .frame(width: 390)
        .controlSize(.small)
    }

    @ViewBuilder private var sceneDescription: some View {
        if let scene = editor.scene {
            HStack(spacing: 8) {
                Toggle("为「\(scene.title)」单独设置菜单", isOn: Binding(
                    get: { model.config.menu.scenes[scene] != nil },
                    set: { setSceneEnabled($0, scene: scene) }
                ))
                .toggleStyle(.checkbox)
                .fixedSize()
                Text(isReadOnly ? "现在沿用通用菜单。" : "这里的修改只影响「\(scene.title)」场景。")
                    .foregroundStyle(.secondary)
            }
            .font(.system(size: 12))
        } else {
            Text(commonSceneDescription)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
    }

    private var commonSceneDescription: String {
        let custom = MenuScene.allCases.filter { model.config.menu.scenes[$0] != nil }
        let suffix = custom.isEmpty ? "" : custom.map { "「\($0.title)」" }.joined(separator: "、") + "已单独设置。"
        return "其他场景没有单独设置时，都用这份菜单。" + suffix
    }

    private var menuList: some View {
        VStack(spacing: 0) {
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
                        .listRowInsets(EdgeInsets(top: 0, leading: 4, bottom: 0, trailing: 4))
                        .listRowSeparator(.hidden)
                        .moveDisabled(row.isEmptyHint)
                }
                .onMove { source, destination in
                    let rows = editor.visibleRows
                    guard let index = source.first, rows.indices.contains(index), !isReadOnly else { return }
                    if editor.drag(rows[index].nodeID, destination: destination) { save() }
                }
            }
            .listStyle(.plain)
            .environment(\.defaultMinListRowHeight, 26)
            .scrollContentBackground(.hidden)
            .background(Color(nsColor: .controlBackgroundColor))
            .onDeleteCommand { removeSelected() }
            .accessibilityLabel("菜单项")
            Divider()
            buttonBar.frame(height: 24)
                .background(.quaternary.opacity(0.35))
        }
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1))
    }

    @ViewBuilder private func listRow(_ row: MenuEditorRow) -> some View {
        if row.isEmptyHint {
            HStack(spacing: 6) {
                Text("空分组不会出现在菜单里。")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Menu {
                    addMenuContent(after: row.nodeID)
                } label: {
                    Text("添加…")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .simultaneousGesture(TapGesture().onEnded { editor.selectedID = row.nodeID })
            }
            .padding(.leading, 20)
            .frame(height: 26)
        } else if let info = editor.info(for: row.nodeID, using: model.config) {
            HStack(spacing: 4) {
                if row.position?.child != nil { Color.clear.frame(width: 14) }
                if let groupID = row.item.groupID {
                    Button { editor.toggleExpanded(row.nodeID) } label: {
                        Image(systemName: editor.expandedGroupIDs.contains(groupID) ? "chevron.down" : "chevron.right")
                            .font(.system(size: 9, weight: .semibold))
                            .frame(width: 12, height: 20)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(editor.expandedGroupIDs.contains(groupID) ? "收起" : "展开")「\(info.title)」")
                } else {
                    Color.clear.frame(width: 12)
                }
                if row.item.kind == .separator {
                    Rectangle().fill(Color(nsColor: .separatorColor)).frame(height: 1)
                    Text("分隔线").font(.system(size: 11)).foregroundStyle(.secondary)
                    Rectangle().fill(Color(nsColor: .separatorColor)).frame(height: 1)
                } else {
                    if let checkState = info.checkState {
                        MenuCheckbox(state: checkState, label: "显示「\(info.title)」") {
                            if editor.toggle(row.nodeID) { save() }
                        }
                        .frame(width: 14, height: 18)
                    }
                    if !info.symbol.isEmpty {
                        Image(systemName: info.symbol)
                            .font(.system(size: 12))
                            .frame(width: 16)
                            .foregroundStyle(info.checkState == .off ? .secondary : .primary)
                    }
                    Text(info.title)
                        .font(.system(size: 12, weight: row.item.isGroup ? .semibold : .regular))
                        .foregroundStyle(info.checkState == .off ? .secondary : .primary)
                        .fixedSize(horizontal: true, vertical: false)
                    Spacer(minLength: 0)
                    if info.sceneWarning != nil {
                        Text("这里不显示").font(.system(size: 10)).foregroundStyle(.orange)
                    } else if info.isEmptyGroup, let groupID = row.item.groupID, !editor.expandedGroupIDs.contains(groupID) {
                        Text("空").font(.system(size: 10)).foregroundStyle(.secondary)
                    }
                }
            }
            .padding(.horizontal, 4)
            .frame(height: 26)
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
                Image(systemName: "plus").frame(width: 28, height: 22)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("添加菜单项")
            Divider().frame(height: 24)
            Button { removeSelected() } label: {
                Image(systemName: "minus").frame(width: 28, height: 22)
            }
            .buttonStyle(.plain)
            .disabled(editor.selectedID == nil)
            .accessibilityLabel("移除所选菜单项")
            Divider().frame(height: 24)
            Menu {
                Button("全部展开") { editor.expandAll() }
                Button("全部收起") { editor.collapseAll() }
                Divider()
                Button("恢复默认菜单…") { pendingAlert = .reset(editor.scene) }
            } label: {
                Image(systemName: "ellipsis").frame(width: 34, height: 22)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .accessibilityLabel("更多操作")
            Spacer(minLength: 0)
            Text("一级菜单 \(MenuEditing.topLevelCount(in: editor.items)) 项")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .padding(.trailing, 8)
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
        if isReadOnly, let scene = editor.scene {
            Text("「\(scene.title)」现在沿用通用菜单，这里只能看。要单独调整，先勾选上方的复选框。")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 34)
        } else if let selectedID = editor.selectedID {
            MenuItemDetail(editor: editor, config: model.config, onChange: save)
                .id(selectedID)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
        } else {
            Text("在左边选中一个菜单项，可以改它的标题、图标和位置。")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 34)
        }
    }

    private func save() {
        model.setMenuItems(editor.items, scene: editor.scene)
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
        case .reset(nil): "恢复默认菜单？"
        case .reset(let scene?): "把「\(scene.title)」的菜单恢复默认？"
        case .inherit(let scene): "让「\(scene.title)」改回沿用通用菜单？"
        }
    }

    var message: String {
        switch self {
        case .reset(nil): "通用菜单会回到默认的样子。自建分组、改过的标题和图标都会去掉。"
        case .reset(let scene?): "「\(scene.title)」的菜单会回到默认的样子。自建分组、改过的标题和图标都会去掉。"
        case .inherit(let scene): "「\(scene.title)」单独做的修改会去掉。"
        }
    }

    var button: String {
        switch self {
        case .reset: "恢复默认"
        case .inherit: "改回通用菜单"
        }
    }
}
