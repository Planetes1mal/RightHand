import AppKit
import Testing
@testable import RightHandKit

@Suite(.language(.simplifiedChinese))
struct SymbolTests {
    /// 名字写错的系统图标不会报错，菜单项只是没有图标，所以逐个确认。
    @Test func everyBuiltInSymbolExists() {
        let settings = TransferSettings(favorites: ["/tmp/a"])
        var config = RightHandConfig()
        config.transfer = settings
        var symbols = MenuAction.all.map(\.symbol) + MenuGroup.allCases.map(\.symbol)
        func collect(_ entries: [MenuEntry]) {
            for entry in entries {
                switch entry {
                case .action(_, _, let symbol), .destination(_, _, _, let symbol): symbols.append(symbol)
                case .submenu(_, _, let symbol, let children):
                    symbols.append(symbol)
                    collect(children)
                case .separator: break
                }
            }
        }
        for scene in MenuScene.allCases { collect(MenuLayout.entries(for: scene.selection, config: config)) }
        for symbol in Set(symbols) where !symbol.isEmpty {
            #expect(NSImage(systemSymbolName: symbol, accessibilityDescription: nil) != nil, "找不到系统图标：\(symbol)")
        }
    }
}
