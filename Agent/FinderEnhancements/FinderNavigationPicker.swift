import AppKit
import SwiftUI

enum FinderNavigationSection: Int, CaseIterable {
    case favorites, opened, recent

    var title: String {
        switch self {
        case .favorites: localized("常用目录")
        case .opened: localized("已打开的位置")
        case .recent: localized("最近访问")
        }
    }
}

struct FinderNavigationPlace: Identifiable {
    let id = UUID()
    let section: FinderNavigationSection
    let name: String
    let url: URL?
    let window: AXUIElement?
    let tab: AXUIElement?

    init(section: FinderNavigationSection, name: String? = nil, url: URL?, window: AXUIElement? = nil, tab: AXUIElement? = nil) {
        self.section = section
        self.name = name.flatMap { $0.isEmpty ? nil : $0 } ?? url?.lastPathComponent ?? "/"
        self.url = url
        self.window = window
        self.tab = tab
    }
}

struct FinderNavigationPicker: View {
    let places: [FinderNavigationPlace]
    let open: (FinderNavigationPlace, Bool) -> Void
    @State private var query = ""
    @State private var selection: UUID?
    @FocusState private var searching: Bool

    private var filtered: [FinderNavigationPlace] {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? places : places.filter {
            $0.name.localizedStandardContains(text) || ($0.url?.path.localizedStandardContains(text) ?? false)
        }
    }

    private var selected: FinderNavigationPlace? {
        filtered.first { $0.id == selection } ?? filtered.first
    }

    var body: some View {
        VStack(spacing: 10) {
            TextField("搜索文件夹名称或路径", text: $query)
                .textFieldStyle(.roundedBorder)
                .focused($searching)
                .onSubmit { if let selected { open(selected, false) } }
                .onKeyPress(.downArrow) { moveSelection(1); return .handled }
                .onKeyPress(.upArrow) { moveSelection(-1); return .handled }
            List(selection: $selection) {
                ForEach(FinderNavigationSection.allCases, id: \.self) { section in
                    let rows = filtered.filter { $0.section == section }
                    if !rows.isEmpty {
                        Section(section.title) {
                            ForEach(rows) { place in
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(verbatim: place.name)
                                    if let url = place.url {
                                        Text(verbatim: url.path).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                    }
                                }
                                .tag(place.id)
                                .contentShape(Rectangle())
                                .simultaneousGesture(TapGesture(count: 2).onEnded { open(place, false) })
                            }
                        }
                    }
                }
            }
            .overlay {
                if filtered.isEmpty { Text("没有匹配的文件夹").foregroundStyle(.secondary) }
            }
            HStack {
                Spacer()
                Button("在新标签页中打开") { if let selected { open(selected, true) } }
                    .disabled(selected?.url == nil)
                Button("前往") { if let selected { open(selected, false) } }
                    .keyboardShortcut(.defaultAction)
                    .disabled(selected == nil)
            }
        }
        .padding(14)
        .onAppear { selection = filtered.first?.id; searching = true }
        .onChange(of: query) { selection = filtered.first?.id }
    }

    private func moveSelection(_ direction: Int) {
        guard !filtered.isEmpty else { return }
        let offset = filtered.firstIndex { $0.id == selection } ?? 0
        selection = filtered[min(max(0, offset + direction), filtered.count - 1)].id
    }
}
