import AppKit
import RightHandKit
import SwiftUI

/// 不激活后台 App 的窗口也要能接收输入。
final class NewItemPanel: NSPanel {
    var onCancel: (() -> Void)?
    override var canBecomeKey: Bool { true }

    override func cancelOperation(_ sender: Any?) {
        onCancel?()
    }
}

struct NewItemView: View {
    let controller: NewItemController
    let kind: NewItemKind

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            NewItemNameField(text: Binding(
                get: { controller.name },
                set: { controller.updateName($0) }
            ), initialSelection: FileNaming.initialSelectionRange(for: controller.name, kind: kind)) {
                controller.create()
            }
            .frame(height: 24)

            if let name = controller.finalName {
                Text("最终名称：\(name)")
                    .foregroundStyle(.secondary)
                    .font(.callout)
            }
            if let message = controller.validationMessage {
                Text(message)
                    .foregroundStyle(.red)
                    .font(.callout)
            }

            HStack {
                Spacer()
                Button("取消") { controller.cancel() }
                    .keyboardShortcut(.cancelAction)
                Button("创建") { controller.create() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 420, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
    }
}
