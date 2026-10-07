import SwiftUI

enum RowStatus {
    case ok(String)
    case attention(String)

    var text: String {
        switch self {
        case .ok(let text), .attention(let text): text
        }
    }

    var isOK: Bool {
        if case .ok = self { true } else { false }
    }
}

/// 一行状态：左边是名称和当前状态，右边是操作按钮。
struct StatusRow<Accessory: View>: View {
    let title: String
    let symbol: String
    let status: RowStatus
    @ViewBuilder let accessory: Accessory

    var body: some View {
        LabeledContent {
            accessory
        } label: {
            Label {
                Text(title)
                HStack(spacing: 4) {
                    Image(systemName: status.isOK ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(status.isOK ? .green : .orange)
                    Text(status.text)
                }
            } icon: {
                Image(systemName: symbol)
            }
        }
    }
}
