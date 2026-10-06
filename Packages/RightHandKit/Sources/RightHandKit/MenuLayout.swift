/// 菜单里的一项。访达右键菜单和快捷键菜单都从这里生成，保证两边一致。
public indirect enum MenuEntry: Sendable, Equatable {
    case action(BuiltinAction)
    case submenu(title: String, symbol: String, entries: [MenuEntry])
    case separator
}

public enum MenuLayout {
    /// 某个场景下要显示的菜单。目前是写死的，M1 起改成按配置生成。
    public static func entries(for context: MenuContext) -> [MenuEntry] {
        [
            .action(.copyPath),
            .action(.openInTerminal),
            .action(.openInEditor),
            .submenu(title: "右手", symbol: "hand.point.up.left", entries: [
                .action(.agentSelfTest),
            ]),
        ]
    }
}

extension BuiltinAction {
    /// 菜单里显示的标题
    public var title: String {
        switch self {
        case .copyPath: "复制路径"
        case .openInTerminal: "在终端打开"
        case .openInEditor: "用 VS Code 打开"
        case .agentSelfTest: "测试后台服务"
        }
    }

    /// 菜单里显示的 SF Symbols 图标
    public var symbol: String {
        switch self {
        case .copyPath: "doc.on.clipboard"
        case .openInTerminal: "apple.terminal"
        case .openInEditor: "chevron.left.forwardslash.chevron.right"
        case .agentSelfTest: "stethoscope"
        }
    }
}
