import Foundation

/// 菜单里能执行的动作。XPC 请求和配置文件都使用稳定的字符串 ID。
public enum MenuAction: Hashable, Sendable {
    case copyPath
    case copyPathAs(PathFormat)
    case copyCustom(String)
    case openInTerminal
    case openInEditor
    case transfer(TransferOperation)
    case newFolder
    case newFile(FileTemplate)
    case agentSelfTest

    public var id: String {
        switch self {
        case .copyPath: "copy.path"
        case .copyPathAs(let format): "copy.path.\(format.rawValue)"
        case .copyCustom(let id): "copy.custom.\(id)"
        case .openInTerminal: "open.terminal"
        case .openInEditor: "open.editor"
        case .transfer(let operation): "transfer.\(operation.rawValue)"
        case .newFolder: "new.folder"
        case .newFile(let template): "new.file.\(template.rawValue)"
        case .agentSelfTest: "debug.selftest"
        }
    }

    public init?(id: String) {
        if id.hasPrefix("copy.custom."), id.count > "copy.custom.".count {
            self = .copyCustom(String(id.dropFirst("copy.custom.".count)))
            return
        }
        guard let action = Self.all.first(where: { $0.id == id }) else { return nil }
        self = action
    }

    public var title: String {
        switch self {
        case .copyPath: localized("复制路径")
        case .copyPathAs(let format): format.title
        case .copyCustom: localized("未命名格式")
        case .openInTerminal: localized("在终端打开")
        case .openInEditor: localized("用编辑器打开")
        case .transfer(let operation): operation.title
        case .newFolder: localized("文件夹")
        case .newFile(let template): template.title
        case .agentSelfTest: localized("测试后台服务")
        }
    }

    public func title(using config: RightHandConfig) -> String {
        switch self {
        case .copyCustom(let id):
            config.copyPath.customFormat(id: id)?.displayName ?? localized("未命名格式")
        case .openInTerminal:
            config.openWith.terminal.bundleID == OpenWithSettings.defaultTerminal.bundleID
                ? localized("在终端打开") : localized("在 \(config.openWith.terminal.name) 中打开")
        case .openInEditor:
            localized("用 \(config.openWith.editor.name) 打开")
        default:
            title
        }
    }

    /// 只有动作位于原本的内置分组时才使用短标题。
    public var defaultGroup: MenuGroup? {
        switch self {
        case .copyPathAs, .copyCustom: .copyPathAs
        case .newFolder, .newFile: .new
        case .agentSelfTest: .more
        case .copyPath, .openInTerminal, .openInEditor, .transfer: nil
        }
    }

    public func fullTitle(using config: RightHandConfig) -> String {
        switch self {
        case .copyPathAs(let format):
            switch format {
            case .fullPath: localized("复制完整路径")
            case .tildePath: localized("复制 ~ 开头的路径")
            case .name: localized("复制名称")
            case .nameWithoutExtension: localized("复制名称（不含扩展名）")
            case .parentPath: localized("复制所在文件夹的路径")
            case .shellEscaped: localized("复制带引号的路径")
            case .fileURL: localized("复制文件 URL")
            case .relativePath: localized("复制相对路径")
            }
        case .copyCustom:
            Self.customFullTitle(name: title(using: config))
        case .newFolder: localized("新建文件夹")
        case .newFile(let template): localized("新建 \(template.title)")
        case .agentSelfTest: localized("测试右手后台服务")
        case .copyPath, .openInTerminal, .openInEditor, .transfer: title(using: config)
        }
    }

    public var symbol: String {
        switch self {
        case .copyPath: "doc.on.clipboard"
        case .copyPathAs, .copyCustom: ""
        case .openInTerminal: "apple.terminal"
        case .openInEditor: "chevron.left.forwardslash.chevron.right"
        case .transfer(.move): "arrow.forward.folder"
        case .transfer(.copy): "plus.rectangle.on.folder"
        case .newFolder: "folder.badge.plus"
        case .newFile(let template): template.symbol
        case .agentSelfTest: "stethoscope"
        }
    }

    public static var all: [MenuAction] {
        [.copyPath] + PathFormat.allCases.map(Self.copyPathAs)
            + [.openInTerminal, .openInEditor, .newFolder]
            + FileTemplate.allCases.map(Self.newFile) + TransferOperation.allCases.map(Self.transfer) + [.agentSelfTest]
    }

    private static func customFullTitle(name: String) -> String {
        // 中文名称紧跟在「复制」后面，其他名称前面留一个空格；两种写法各有一条译文。
        name.range(of: #"^\p{Han}"#, options: .regularExpression) == nil
            ? localized("复制 \(name)") : localized("复制\(name)")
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
        case .markdown: localized("Markdown 文件")
        case .word: localized("Word 文档")
        }
    }

    public var baseName: String { localized("未命名") }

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
