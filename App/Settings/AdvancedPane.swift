import RightHandKit
import SwiftUI

struct AdvancedPane: View {
    @Environment(AppModel.self) private var model
    @State private var confirmingReset = false
    @State private var resetDone = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 10) {
                    groupTitle(localized("服务"))
                    PaneGroup {
                        stateRow(localized("访达扩展"), status: model.extensionEnabled ? .ok(localized("已启用")) : .attention(localized("未启用，右键菜单不会出现"))) {
                            Button("扩展设置…") { model.openExtensionSettings() }
                        }
                        Divider()
                        stateRow(localized("后台服务"), status: model.agentRowStatus) { agentButton }
                        Divider()
                        maintenanceRow(localized("菜单栏图标")) {
                            if !model.config.showsMenuBarIcon {
                                Text("已隐藏，打开「右手」App 进入设置")
                                    .foregroundStyle(.secondary)
                            }
                        } accessory: {
                            Toggle("在菜单栏显示图标", isOn: Binding(
                                get: { model.config.showsMenuBarIcon },
                                set: { model.setShowsMenuBarIcon($0) }
                            ))
                            .toggleStyle(.switch)
                            .controlSize(.mini)
                            .labelsHidden()
                        }
                        .help("隐藏图标不影响后台服务运行")
                        Divider()
                        maintenanceRow(localized("语言")) {
                            EmptyView()
                        } accessory: {
                            Picker("语言", selection: Binding(
                                get: { model.config.language },
                                set: { model.setLanguage($0) }
                            )) {
                                Text("跟随系统").tag(AppLanguage.system)
                                // 语言的名字用它自己的写法，不翻译。
                                Text(verbatim: "简体中文").tag(AppLanguage.simplifiedChinese)
                                Text(verbatim: "English").tag(AppLanguage.english)
                            }
                            .labelsHidden()
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 10) {
                    groupTitle(localized("权限"))
                    PaneGroup {
                        stateRow(localized("辅助功能"), status: model.accessibilityRowStatus) {
                            if model.agentRuntime?.accessibilityTrusted == false {
                                Button("去授权…") { model.requestAccessibility() }
                            }
                        }
                        .help("用于监听访达中的快捷键")
                        Divider()
                        stateRow(localized("控制访达"), status: model.finderAutomationRowStatus) {
                            switch model.agentRuntime?.finderAutomation {
                            case .notDetermined: Button("授权…") { model.requestFinderAutomation() }
                            case .denied: Button("系统设置…") { model.requestFinderAutomation() }
                            default: EmptyView()
                            }
                        }
                        .help("用于读取访达里选中的项目")
                    }
                }
                VStack(alignment: .leading, spacing: 10) {
                    groupTitle(localized("维护"))
                    PaneGroup {
                        maintenanceRow(localized("服务连接")) {
                            if model.isTestingConnection {
                                Text("正在连接…").foregroundStyle(.secondary)
                            } else if let result = model.connectionResult {
                                switch result {
                                case .connected: StatusValue(status: .ok(localized("连接正常")))
                                case .failed(let reason): StatusValue(status: .attention(localized("连接失败：\(reason)")))
                                }
                            }
                        } accessory: {
                            Button(model.isTestingConnection ? "测试中…" : "测试连接") {
                                Task { await model.testConnection() }
                            }
                            .disabled(model.isTestingConnection)
                        }
                        Divider()
                        maintenanceRow(localized("配置文件")) {
                            EmptyView()
                        } accessory: {
                            Button("在访达中显示") { model.revealConfig() }
                        }
                        Divider()
                        maintenanceRow(localized("所有设置")) {
                            if resetDone { StatusValue(status: .ok(localized("已恢复默认设置"))) }
                        } accessory: {
                            Button("恢复默认设置…", role: .destructive) { confirmingReset = true }
                        }
                    }
                }
            }
            .frame(width: SettingsLayout.formWidth)
            .padding(.vertical, 28)
            .frame(maxWidth: .infinity)
        }
        .onDisappear { resetDone = false }
        .alert("恢复默认设置？", isPresented: $confirmingReset) {
            Button("取消", role: .cancel) {}
            Button("恢复默认", role: .destructive) { resetDone = model.resetAllSettings() }
        } message: {
            Text("菜单、复制格式、打开方式和快捷键都会回到默认。\n自建分组、自定义格式和常用归档目录会被删掉。")
        }
    }

    private func groupTitle(_ title: String) -> some View {
        SectionTitle(title)
    }

    private func stateRow<Accessory: View>(_ title: String, status: RowStatus,
                                          @ViewBuilder accessory: () -> Accessory) -> some View {
        maintenanceRow(title) {
            StatusValue(status: status)
        } accessory: {
            accessory()
        }
    }

    private func maintenanceRow<Value: View, Accessory: View>(
        _ title: String, @ViewBuilder value: () -> Value, @ViewBuilder accessory: () -> Accessory
    ) -> some View {
        HStack(spacing: 16) {
            Text(title)
                .frame(width: 132, alignment: .leading)
            HStack(spacing: 0) {
                value()
                Spacer(minLength: 0)
            }
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            accessory()
                .fixedSize()
                .frame(width: 144, alignment: .trailing)
        }
        .padding(.vertical, 10)
        .frame(minHeight: 48)
    }

    @ViewBuilder private var agentButton: some View {
        switch model.agentStatus {
        case .enabled: Button("停用") { model.disableAgent() }
        case .requiresApproval: Button("系统设置…") { model.openLoginItemsSettings() }
        case .notRegistered, .missingConfiguration: Button("启用") { model.enableAgent() }
        }
    }
}
