import Foundation
import Testing
@testable import RightHandKit

struct BuiltinActionTests {
    @Test(arguments: BuiltinAction.allCases)
    func menuTagRoundTrip(action: BuiltinAction) {
        #expect(action.menuTag > 0)
        #expect(BuiltinAction(menuTag: action.menuTag) == action)
    }

    @Test(arguments: [0, -1, 999])
    func unknownTagHasNoAction(tag: Int) {
        #expect(BuiltinAction(menuTag: tag) == nil)
    }
}

struct AgentRequestTests {
    @Test func jsonRoundTrip() throws {
        let request = AgentRequest(
            action: BuiltinAction.openInTerminal.rawValue,
            context: .items,
            paths: ["/Users/tester/a.txt", "/Users/tester/中文 文件夹"],
            targetPath: "/Users/tester"
        )
        let data = try JSONEncoder().encode(request)
        #expect(try JSONDecoder().decode(AgentRequest.self, from: data) == request)
    }

    @Test func itemsUseSelection() {
        let request = AgentRequest(action: "x", context: .items, paths: ["/a", "/b"], targetPath: "/a")
        #expect(request.subjectPaths == ["/a", "/b"])
    }

    @Test func containerUsesCurrentFolder() {
        // 右键空白处时就算还有选中项，操作对象也应该是当前文件夹
        let request = AgentRequest(action: "x", context: .container, paths: ["/dir/a"], targetPath: "/dir")
        #expect(request.subjectPaths == ["/dir"])
    }

    @Test func fallsBackWhenSelectionIsEmpty() {
        let request = AgentRequest(action: "x", context: .toolbar, paths: [], targetPath: "/dir")
        #expect(request.subjectPaths == ["/dir"])
        let nothing = AgentRequest(action: "x", context: .items, paths: [], targetPath: nil)
        #expect(nothing.subjectPaths.isEmpty)
    }
}

struct CodeSigningTests {
    @Test func requirementListsAllIdentifiers() {
        let requirement = CodeSigning.requirement(teamID: "ABCDE12345", identifiers: ["com.a.App", "com.a.App.Ext"])
        #expect(requirement == #"anchor apple generic and certificate leaf[subject.OU] = "ABCDE12345" and (identifier "com.a.App" or identifier "com.a.App.Ext")"#)
    }
}
