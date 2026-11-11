/// 访达里的包（例如 .app）按文件处理，磁盘和卷宗按文件夹处理。
public enum ItemKind: String, Sendable {
    case file, folder
}

public struct MenuSelection: Sendable, Equatable {
    public var context: MenuContext
    /// 空白处或侧边栏没有选中项目。
    public var itemKinds: [ItemKind]

    public init(context: MenuContext, itemKinds: [ItemKind]) {
        self.context = context
        self.itemKinds = itemKinds
    }
}

extension MenuAction {
    /// 两种菜单共用的可见性规则，不依赖界面或文件系统。
    public func isVisible(for selection: MenuSelection) -> Bool {
        switch self {
        case .newFolder, .newFile:
            MenuScene(selection: selection) == .folder || MenuScene(selection: selection) == .container
        case .transfer:
            (selection.context == .items || selection.context == .toolbar) && !selection.itemKinds.isEmpty
        default:
            true
        }
    }
}
