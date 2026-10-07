import RightHandKit
import SwiftUI

struct QuickMenuPage: View {
    @Environment(AppModel.self) private var model
    let showPermissions: () -> Void
    @State private var recordingHint: String?

    var body: some View {
        Form {
            Section {
                Toggle(isOn: Binding(
                    get: { model.config.quickMenu.enabled },
                    set: { model.setQuickMenuEnabled($0) }
                )) {
                    Text("在访达里用快捷键呼出右手菜单")
                    Text("菜单出现在鼠标位置，作用于选中的项目；没有选中时作用于当前文件夹")
                }

                LabeledContent("快捷键") {
                    HotKeyRecorder(hotKey: model.config.quickMenu.hotKey, config: model.config,
                                   onChange: model.setQuickMenuHotKey, onHint: { recordingHint = $0 })
                }
                .disabled(!model.config.quickMenu.enabled)

                if let recordingHint { Text(recordingHint).foregroundStyle(.orange) }

                if !model.accessibilityRowStatus.isOK || !model.finderAutomationRowStatus.isOK {
                    LabeledContent {
                        Button("去授权…", action: showPermissions)
                    } label: {
                        Text("快捷键菜单需要辅助功能和控制访达的权限。")
                            .foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text("快捷键菜单")
            } footer: {
                Text("访达扩展的菜单项只能排在右键菜单最后，快捷键菜单是给常用操作的快速入口。它需要两个权限：辅助功能用来监听快捷键，控制访达用来读取你选中的项目。")
            }
        }
        .formStyle(.grouped)
    }
}
