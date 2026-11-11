/// 菜单配置使用的四个场景。侧边栏和工具栏复用相应场景。
public enum MenuScene: String, CaseIterable, Sendable {
    case file, folder, multiple, container

    public init(selection: MenuSelection) {
        switch selection.context {
        case .container:
            self = .container
        case .sidebar:
            self = .folder
        case .items, .toolbar:
            switch selection.itemKinds.count {
            case 0: self = .container
            case 1: self = selection.itemKinds[0] == .folder ? .folder : .file
            default: self = .multiple
            }
        }
    }

    /// 预览使用的代表性选择。
    public var selection: MenuSelection {
        switch self {
        case .file: MenuSelection(context: .items, itemKinds: [.file])
        case .folder: MenuSelection(context: .items, itemKinds: [.folder])
        case .multiple: MenuSelection(context: .items, itemKinds: [.file, .folder])
        case .container: MenuSelection(context: .container, itemKinds: [])
        }
    }

    public var title: String {
        switch self {
        case .file: localized("文件")
        case .folder: localized("文件夹")
        case .multiple: localized("多选")
        case .container: localized("空白处")
        }
    }
}
