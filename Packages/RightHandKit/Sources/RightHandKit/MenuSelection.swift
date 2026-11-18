public enum ItemKind: String, Sendable {
    case file, folder
}

public struct MenuSelection: Sendable, Equatable {
    public var context: MenuContext
    public var itemKinds: [ItemKind]

    public init(context: MenuContext, itemKinds: [ItemKind]) {
        self.context = context
        self.itemKinds = itemKinds
    }
}

extension MenuAction {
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
