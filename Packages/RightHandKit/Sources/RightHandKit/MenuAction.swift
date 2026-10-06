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
        case .openInEditor: "用 VS Code 打开"
        case .newFolder: "文件夹"
        case .newFile(let template): template.title
        case .agentSelfTest: "测试后台服务"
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

    /// 接入动态 tag 前的临时映射，保持原来的四项菜单可以执行。
    public var menuTag: Int { Self.all.firstIndex(of: self)! + 1 }

    public init?(menuTag: Int) {
        let index = menuTag - 1
        guard Self.all.indices.contains(index) else { return nil }
        self = Self.all[index]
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
