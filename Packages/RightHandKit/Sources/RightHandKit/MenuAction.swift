/// 菜单里能执行的动作。XPC 请求和配置文件都使用稳定的字符串 ID。
public enum MenuAction: Hashable, Sendable {
    case copyPath
    case copyPathAs(PathFormat)
    case openInTerminal
    case openInEditor
    case newFolder
    case newFile(FileTemplate)
    case agentSelfTest

    public var id: String {
        switch self {
        case .copyPath: "copy.path"
        case .copyPathAs(let format): "copy.path.\(format.rawValue)"
        case .openInTerminal: "open.terminal"
        case .openInEditor: "open.editor"
        case .newFolder: "new.folder"
        case .newFile(let template): "new.file.\(template.rawValue)"
        case .agentSelfTest: "debug.selftest"
        }
    }

    public init?(id: String) {
        guard let action = Self.all.first(where: { $0.id == id }) else { return nil }
        self = action
    }

    public var title: String {
        switch self {
        case .copyPath: "复制路径"
        case .copyPathAs(let format): format.title
        case .openInTerminal: "在终端打开"
        case .openInEditor: "用编辑器打开"
        case .newFolder: "文件夹"
        case .newFile(let template): template.title
        case .agentSelfTest: "测试后台服务"
        }
    }

    public func title(using config: RightHandConfig) -> String {
        switch self {
        case .openInTerminal:
            config.openWith.terminal.bundleID == OpenWithSettings.defaultTerminal.bundleID
                ? "在终端打开" : "在 \(config.openWith.terminal.name) 中打开"
        case .openInEditor:
            "用 \(config.openWith.editor.name) 打开"
        default:
            title
        }
    }

    /// 只有动作位于原本的内置分组时才使用短标题。
    public var defaultGroup: MenuGroup? {
        switch self {
        case .copyPathAs: .copyPathAs
        case .newFolder, .newFile: .new
        case .agentSelfTest: .more
        case .copyPath, .openInTerminal, .openInEditor: nil
        }
    }

    public func fullTitle(using config: RightHandConfig) -> String {
        switch self {
        case .copyPathAs(let format):
            switch format {
            case .fullPath: "复制完整路径"
            case .tildePath: "复制 ~ 开头的路径"
            case .name: "复制名称"
            case .nameWithoutExtension: "复制名称（不含扩展名）"
            case .parentPath: "复制所在文件夹的路径"
            case .shellEscaped: "复制带引号的路径"
            case .fileURL: "复制文件 URL"
            }
        case .newFolder: "新建文件夹"
        case .newFile(let template): "新建 \(template.title)"
        case .agentSelfTest: "测试右手后台服务"
        case .copyPath, .openInTerminal, .openInEditor: title(using: config)
        }
    }

    public var symbol: String {
        switch self {
        case .copyPath: "doc.on.clipboard"
        case .copyPathAs: ""
        case .openInTerminal: "apple.terminal"
        case .openInEditor: "chevron.left.forwardslash.chevron.right"
        case .newFolder: "folder.badge.plus"
        case .newFile(let template): template.symbol
        case .agentSelfTest: "stethoscope"
        }
    }

    public static var all: [MenuAction] {
        [.copyPath] + PathFormat.allCases.map(Self.copyPathAs)
            + [.openInTerminal, .openInEditor, .newFolder]
            + FileTemplate.allCases.map(Self.newFile) + [.agentSelfTest]
    }

}

/// 内置文件类型。无模板资源的类型创建为空文件。
public enum FileTemplate: String, CaseIterable, Codable, Sendable {
    case markdown
    case word

    public var fileExtension: String {
        switch self {
        case .markdown: "md"
        case .word: "docx"
        }
    }

    public var title: String {
        switch self {
        case .markdown: "Markdown 文件"
        case .word: "Word 文档"
        }
    }

    public var baseName: String { "未命名" }

    public var symbol: String {
        switch self {
        case .markdown: "doc.text"
        case .word: "doc.richtext"
        }
    }

    public var resourceName: String? {
        switch self {
        case .markdown: nil
        case .word: "Blank"
        }
    }
}
