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
    @State private var selection: TextSelection?
    @FocusState private var isNameFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField("名称", text: Binding(
                get: { controller.name },
                set: { controller.updateName($0) }
            ), selection: $selection)
            .textFieldStyle(.roundedBorder)
            .focused($isNameFocused)
            .onSubmit { controller.create() }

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
        .task {
            isNameFocused = true
            await Task.yield()
            let name = controller.name
            let end = kind.fileExtension.flatMap { _ in name.lastIndex(of: ".") } ?? name.endIndex
            selection = TextSelection(range: name.startIndex..<end)
        }
    }
}
