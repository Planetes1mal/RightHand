/// 菜单里的一项。访达右键菜单和快捷键菜单都从这里生成，保证两边一致。
public indirect enum MenuEntry: Sendable, Equatable {
    case action(MenuAction)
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
