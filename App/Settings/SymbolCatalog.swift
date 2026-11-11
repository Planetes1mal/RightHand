import AppKit
import OSLog
import RightHandKit

/// 附录 A 的图标候选；首次使用时按本机 SF Symbols 可用性筛选。
enum SymbolCatalog {
    struct Entry: Identifiable {
        let name: String
        /// 关键词留着键，显示和搜索时再取译文，换语言后不用重建这张表。
        let keywords: [String.LocalizationValue]
        var id: String { name }
        var label: String { keywords.map { localized($0) }.joined(separator: localized("、")) }
    }

    private static let logger = Logger(subsystem: SharedConstants.appBundleID, category: "Settings")
    private static let candidates: [Entry] = [
        Entry(name: "doc.on.clipboard", keywords: ["剪贴板", "复制"]),
        Entry(name: "doc.on.doc", keywords: ["两份文稿", "复制"]),
        Entry(name: "apple.terminal", keywords: ["终端"]),
        Entry(name: "chevron.left.forwardslash.chevron.right", keywords: ["代码", "编辑器"]),
        Entry(name: "plus.square.on.square", keywords: ["新建"]),
        Entry(name: "folder.badge.plus", keywords: ["新建文件夹"]),
        Entry(name: "doc.text", keywords: ["文本", "文稿"]),
        Entry(name: "doc.richtext", keywords: ["富文本", "文档"]),
        Entry(name: "hand.point.up.left", keywords: ["手", "右手"]),
        Entry(name: "stethoscope", keywords: ["检测", "诊断"]),
        Entry(name: "star", keywords: ["星标", "收藏"]),
        Entry(name: "folder", keywords: ["文件夹"]),
        Entry(name: "bookmark", keywords: ["书签"]),
        Entry(name: "tag", keywords: ["标签"]),
        Entry(name: "bolt", keywords: ["闪电", "快速"]),
        Entry(name: "flag", keywords: ["旗帜"]),
        Entry(name: "link", keywords: ["链接"]),
        Entry(name: "doc", keywords: ["文稿", "文件"]),
        Entry(name: "doc.plaintext", keywords: ["纯文本"]),
        Entry(name: "doc.badge.plus", keywords: ["新建文件"]),
        Entry(name: "square.on.square", keywords: ["复制", "副本"]),
        Entry(name: "folder.badge.gearshape", keywords: ["文件夹设置"]),
        Entry(name: "terminal", keywords: ["命令行", "终端"]),
        Entry(name: "curlybraces", keywords: ["花括号", "代码"]),
        Entry(name: "swift", keywords: ["Swift"]),
        Entry(name: "applescript", keywords: ["AppleScript", "脚本"]),
        Entry(name: "paperclip", keywords: ["回形针", "附件"]),
        Entry(name: "heart", keywords: ["喜欢"]),
        Entry(name: "pin", keywords: ["图钉", "固定"]),
        Entry(name: "bell", keywords: ["提醒"]),
        Entry(name: "tray", keywords: ["托盘", "收件"]),
        Entry(name: "archivebox", keywords: ["归档"]),
        Entry(name: "shippingbox", keywords: ["包裹", "打包"]),
        Entry(name: "hammer", keywords: ["锤子", "构建"]),
        Entry(name: "wrench.and.screwdriver", keywords: ["工具"]),
        Entry(name: "gearshape", keywords: ["齿轮", "设置"]),
        Entry(name: "gearshape.2", keywords: ["齿轮", "高级"]),
        Entry(name: "command", keywords: ["命令键", "快捷键"]),
        Entry(name: "keyboard", keywords: ["键盘"]),
        Entry(name: "globe", keywords: ["网址", "网络"]),
        Entry(name: "safari", keywords: ["Safari", "浏览器"]),
        Entry(name: "house", keywords: ["主目录", "主页"]),
        Entry(name: "magnifyingglass", keywords: ["搜索"]),
        Entry(name: "pencil", keywords: ["铅笔", "编辑"]),
        Entry(name: "square.and.pencil", keywords: ["编辑", "撰写"]),
        Entry(name: "square.and.arrow.up", keywords: ["分享", "导出"]),
        Entry(name: "arrow.up.forward.app", keywords: ["打开 App"]),
        Entry(name: "arrow.triangle.branch", keywords: ["分支", "Git"]),
        Entry(name: "quote.bubble", keywords: ["引用", "气泡"]),
        Entry(name: "text.quote", keywords: ["引用"]),
        Entry(name: "bubble.left", keywords: ["气泡", "消息"]),
        Entry(name: "list.bullet", keywords: ["列表"]),
        Entry(name: "number", keywords: ["井号", "编号"]),
        Entry(name: "textformat", keywords: ["文字格式"]),
        Entry(name: "checkmark.circle", keywords: ["对勾", "完成"]),
        Entry(name: "info.circle", keywords: ["信息"]),
        Entry(name: "photo", keywords: ["照片", "图片"]),
        Entry(name: "film", keywords: ["影片", "视频"]),
        Entry(name: "music.note", keywords: ["音乐"]),
        Entry(name: "book", keywords: ["书"]),
        Entry(name: "briefcase", keywords: ["公文包", "工作"]),
        Entry(name: "calendar", keywords: ["日历"]),
        Entry(name: "clock", keywords: ["时钟", "时间"]),
        Entry(name: "lock", keywords: ["锁"]),
        Entry(name: "key", keywords: ["钥匙"]),
        Entry(name: "person", keywords: ["人"]),
        Entry(name: "cloud", keywords: ["云"]),
        Entry(name: "externaldrive", keywords: ["外接磁盘"]),
        Entry(name: "desktopcomputer", keywords: ["电脑"]),
        Entry(name: "server.rack", keywords: ["服务器"]),
        Entry(name: "cpu", keywords: ["芯片"]),
        Entry(name: "scissors", keywords: ["剪刀"]),
        Entry(name: "paintbrush", keywords: ["画笔"]),
        Entry(name: "wand.and.stars", keywords: ["魔棒"]),
        Entry(name: "sparkles", keywords: ["闪光"]),
        Entry(name: "lightbulb", keywords: ["灯泡", "想法"]),
        Entry(name: "leaf", keywords: ["叶子"]),
        Entry(name: "flame", keywords: ["火焰"]),
        Entry(name: "eye", keywords: ["眼睛", "查看"]),
        Entry(name: "square.grid.2x2", keywords: ["网格"]),
        Entry(name: "rectangle.stack", keywords: ["堆叠"]),
        Entry(name: "envelope", keywords: ["信封", "邮件"]),
        Entry(name: "paperplane", keywords: ["纸飞机", "发送"]),
        Entry(name: "printer", keywords: ["打印"]),
        Entry(name: "puzzlepiece.extension", keywords: ["扩展", "拼图"]),
    ]

    static let entries: [Entry] = {
        let missing = candidates.filter { NSImage(systemSymbolName: $0.name, accessibilityDescription: nil) == nil }
        if !missing.isEmpty {
            let names = missing.map(\.name).joined(separator: "、")
            logger.warning("本机不支持这些候选图标，已从选择器中去掉：\(names, privacy: .public)")
        }
        let missingNames = Set(missing.map(\.name))
        return candidates.filter { !missingNames.contains($0.name) }
    }()

    static let groupSymbols: [Entry] = {
        ["star", "folder", "bookmark", "tag", "bolt", "flag", "link", "hand.point.up.left"].compactMap { name in
            entries.first { $0.name == name }
        }
    }()

    static func matches(_ query: String) -> [Entry] {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return entries }
        var matches = entries.filter { entry in
            entry.name.localizedCaseInsensitiveContains(query)
                || entry.keywords.contains { localized($0).localizedCaseInsensitiveContains(query) }
        }
        if NSImage(systemSymbolName: query, accessibilityDescription: nil) != nil {
            let exact = entries.first { $0.name == query } ?? Entry(name: query, keywords: [String.LocalizationValue(query)])
            matches.removeAll { $0.name == query }
            matches.insert(exact, at: 0)
        }
        return matches
    }
}
