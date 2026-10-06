import Testing
@testable import RightHandKit

struct MenuLayoutTests {
    private func actions(in entries: [MenuEntry]) -> [MenuAction] {
        entries.flatMap { entry -> [MenuAction] in
            switch entry {
            case .action(let action): [action]
            case .submenu(_, _, let children): actions(in: children)
            case .separator: []
            }
        }
    }

    @Test(arguments: [MenuContext.items, .container, .sidebar, .toolbar])
    func everyActionAppearsExactlyOnce(context: MenuContext) {
        let found = actions(in: MenuLayout.entries(for: context))
        #expect(found.count == Set(found).count)
        #expect(Set(found) == Set([MenuAction.copyPath, .openInTerminal, .openInEditor, .agentSelfTest]))
    }

    @Test(arguments: MenuAction.all)
    func everyActionHasTitleAndIcon(action: MenuAction) {
        #expect(!action.title.isEmpty)
        if case .copyPathAs = action {
            #expect(action.symbol.isEmpty)
        } else {
            #expect(!action.symbol.isEmpty)
        }
    }
}
