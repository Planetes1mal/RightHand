import Testing
@testable import RightHandKit

struct MenuLayoutTests {
    private func actions(in entries: [MenuEntry]) -> [BuiltinAction] {
        entries.flatMap { entry -> [BuiltinAction] in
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
        #expect(Set(found) == Set(BuiltinAction.allCases))
    }

    @Test(arguments: BuiltinAction.allCases)
    func everyActionHasTitleAndIcon(action: BuiltinAction) {
        #expect(!action.title.isEmpty)
        #expect(!action.symbol.isEmpty)
    }
}
