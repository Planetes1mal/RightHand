import RightHandKit
import SwiftUI

struct NewGroupSheet: View {
    let items: [MenuItemConfig]
    let config: RightHandConfig
    let onCreate: (MenuEditResult) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var symbol = "star"
    @State private var selected: Set<MenuPosition> = []
    @FocusState private var nameFocused: Bool

    private var candidates: [MenuGroupCandidate] { MenuEditing.newGroupCandidates(in: items, using: config) }
    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canCreate: Bool { !trimmedName.isEmpty && !selected.isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("新建分组").font(.title3).fontWeight(.semibold)
            HStack(spacing: 10) {
                Text("名称").foregroundStyle(.secondary).frame(width: 32, alignment: .leading)
                TextField("例如：常用", text: $name)
                    .textFieldStyle(.roundedBorder)
                    .focused($nameFocused)
                    .accessibilityLabel("分组名称")
            }
            HStack(spacing: 10) {
                Text("图标").foregroundStyle(.secondary).frame(width: 32, alignment: .leading)
                HStack(spacing: 2) {
                    ForEach(SymbolCatalog.groupSymbols) { choice in
                        Button { symbol = choice.name } label: {
                            Image(systemName: choice.name)
                                .font(.system(size: 17))
                                .frame(width: 30, height: 28)
                                .foregroundStyle(symbol == choice.name ? Color.white : Color.primary)
                                .background(symbol == choice.name ? Color.accentColor : .clear, in: RoundedRectangle(cornerRadius: 6))
                        }
                        .buttonStyle(.plain)
                        .help(choice.label)
                        .accessibilityLabel(choice.label)
                        .accessibilityAddTraits(symbol == choice.name ? .isSelected : [])
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("分组图标")
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("菜单项").font(.callout)
                ScrollView([.vertical, .horizontal]) {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(candidates, id: \.position) { candidate in
                            HStack(spacing: 8) {
                                MenuCheckbox(
                                    state: selected.contains(candidate.position) ? .on : .off,
                                    label: candidate.title
                                ) { toggle(candidate.position) }
                                .frame(width: 14, height: 14)
                                Button { toggle(candidate.position) } label: {
                                    Text(candidate.title).fixedSize()
                                }
                                .buttonStyle(.plain)
                                Spacer(minLength: 12)
                                Text(candidate.locationTitle)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .fixedSize()
                            }
                            .frame(minWidth: 378, minHeight: 32)
                            .padding(.horizontal, 10)
                        }
                    }
                    .padding(.vertical, 4)
                }
                .frame(height: 196)
                .settingsSurface()
                .accessibilityLabel("放进分组的菜单项")
            }
            HStack(alignment: .center, spacing: 8) {
                if !selected.isEmpty {
                    Text("将移动 \(selected.count) 个菜单项")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Button("取消") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("创建", action: create)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canCreate)
            }
        }
        .controlSize(.small)
        .padding(24)
        .frame(width: 460)
        .onAppear { nameFocused = true }
    }

    private func toggle(_ position: MenuPosition) {
        if selected.contains(position) { selected.remove(position) }
        else { selected.insert(position) }
    }

    private func create() {
        guard canCreate else { return }
        onCreate(MenuEditing.creatingGroup(in: items, selected: Array(selected), title: trimmedName, symbol: symbol))
        dismiss()
    }
}
