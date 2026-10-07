import SwiftUI

struct SymbolPicker: View {
    let currentSymbol: String
    let onSelect: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @FocusState private var searchFocused: Bool

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 2), count: 10)

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                TextField("搜索，例如：链接、星标", text: $query)
                    .textFieldStyle(.roundedBorder)
                    .focused($searchFocused)
                    .accessibilityLabel("搜索图标")
                Button("不用图标") { choose("") }
                    .fixedSize()
                Button { dismiss() } label: {
                    Image(systemName: "xmark").frame(width: 20, height: 20)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .accessibilityLabel("关闭")
            }
            let matches = SymbolCatalog.matches(query)
            if matches.isEmpty {
                Text("没有找到匹配的图标。")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 6)
            } else {
                LazyVGrid(columns: columns, spacing: 2) {
                    ForEach(matches) { symbol in
                        Button { choose(symbol.name) } label: {
                            Image(systemName: symbol.name)
                                .font(.system(size: 17))
                                .frame(maxWidth: .infinity)
                                .frame(height: 30)
                                .foregroundStyle(currentSymbol == symbol.name ? Color.white : Color.primary)
                                .background(currentSymbol == symbol.name ? Color.accentColor : .clear, in: RoundedRectangle(cornerRadius: 6))
                        }
                        .buttonStyle(.plain)
                        .help("\(symbol.label)（\(symbol.name)）")
                        .accessibilityLabel(symbol.label)
                        .accessibilityAddTraits(currentSymbol == symbol.name ? .isSelected : [])
                    }
                }
            }
            Text("也可以直接输入 SF Symbols 的英文名。")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .controlSize(.small)
        .padding(10)
        .frame(width: 350)
        .onAppear { searchFocused = true }
        .onExitCommand { dismiss() }
    }

    private func choose(_ symbol: String) {
        onSelect(symbol)
        dismiss()
    }
}
