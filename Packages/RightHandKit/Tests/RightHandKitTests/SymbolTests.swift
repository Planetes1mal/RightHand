import AppKit
import Testing
@testable import RightHandKit

@Suite(.language(.simplifiedChinese))
struct SymbolTests {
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
