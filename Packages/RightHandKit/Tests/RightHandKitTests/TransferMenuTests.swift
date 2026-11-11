import Foundation
import Testing
@testable import RightHandKit

@Suite(.language(.simplifiedChinese))
struct TransferMenuTests {
    @Test func destinationsShareListsAndKeepPinnedItemsOutOfRecentSection() throws {
        var config = RightHandConfig()
        config.transfer = TransferSettings(favorites: ["/Projects/Archive", "/Documents/Archive"])
        let history = TransferHistory(destinations: ["/Projects/Archive", "/Downloads/Done"])
        let entries = MenuLayout.entries(for: MenuScene.file.selection, config: config, history: history)
        for operation in TransferOperation.allCases {
            let item = try #require(entries.first {
                if case .submenu(let id, _, _, _) = $0 { return id == MenuAction.transfer(operation).id }
                return false
            })
            guard case .submenu(_, _, _, let destinations) = item else { return }
            #expect(destinations == [
                .destination(operation, path: "/Projects/Archive", title: "/Projects/Archive", symbol: "pin.fill"),
                .destination(operation, path: "/Documents/Archive", title: "/Documents/Archive", symbol: "pin.fill"),
                .separator,
                .destination(operation, path: "/Downloads/Done", title: "Done", symbol: "clock"),
                .separator,
                .destination(operation, path: nil, title: "选择文件夹…", symbol: "folder"),
            ])
        }
    }

    @Test func allEntrypointsUseSameSelectedItemMenu() {
        let config = RightHandConfig()
        for kinds: [ItemKind] in [[.file], [.folder], [.file, .folder]] {
            #expect(MenuLayout.entries(for: .init(context: .items, itemKinds: kinds), config: config)
                    == MenuLayout.entries(for: .init(context: .toolbar, itemKinds: kinds), config: config))
        }
        #expect(MenuLayout.entries(for: .init(context: .toolbar, itemKinds: []), config: config)
                == MenuLayout.entries(for: MenuScene.container.selection, config: config))
    }

    @Test func migrationPreservesOldMenusAndOnlyAddsMissingActionsOnce() throws {
        let oldItems = [
            MenuItemConfig(kind: .action(.openInEditor), title: "项目", symbol: "folder"),
            MenuItemConfig(kind: .customGroup(id: "mine"), title: "我的菜单", children: [
                MenuItemConfig(kind: .action(.copyPath), enabled: false),
            ]),
        ]
        let config = RightHandConfig(menu: MenuConfig(items: oldItems, scenes: [.file: oldItems, .container: oldItems]))
        let encoded = try JSONEncoder().encode(config)
        var object = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        object.removeValue(forKey: "transfer")
        let migrated = try JSONDecoder().decode(RightHandConfig.self, from: JSONSerialization.data(withJSONObject: object))
        #expect(Array(migrated.menu.items.prefix(oldItems.count)) == oldItems)
        #expect(migrated.menu.items.count == oldItems.count + 2)
        #expect(migrated.menu.scenes[.file]?.count == oldItems.count + 2)
        #expect(migrated.menu.scenes[.container] == oldItems)
        #expect(migrated.menu.addingFileTransfers() == migrated.menu)

        var customized = migrated
        customized.menu.items.removeAll { $0.kind == .action(.transfer(.copy)) }
        let reread = try JSONDecoder().decode(RightHandConfig.self, from: JSONEncoder().encode(customized))
        #expect(reread.menu == customized.menu)
    }

    @Test func destinationSurvivesTransportWithoutChangingSourceSnapshot() throws {
        let request = AgentRequest(action: "transfer.move", context: .toolbar,
                                   paths: ["/source/a", "/source/b"], targetPath: "/source", destinationPath: "/target")
        let decoded = try JSONDecoder().decode(AgentRequest.self, from: JSONEncoder().encode(request))
        #expect(decoded == request)
        #expect(decoded.subjectPaths == ["/source/a", "/source/b"])
        let legacy = Data(#"{"action":"open.editor","context":"container","paths":[],"targetPath":"/project"}"#.utf8)
        let oldRequest = try JSONDecoder().decode(AgentRequest.self, from: legacy)
        #expect(oldRequest.destinationPath == nil)
        #expect(oldRequest.subjectPaths == ["/project"])
    }
}
