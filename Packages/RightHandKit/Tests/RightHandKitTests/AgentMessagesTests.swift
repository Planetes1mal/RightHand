import Foundation
import Testing
@testable import RightHandKit

@Suite(.language(.simplifiedChinese))
struct MenuActionTests {
    @Test(arguments: MenuAction.all)
    func idRoundTrip(action: MenuAction) {
        #expect(MenuAction(id: action.id) == action)
    }

    @Test func idsAreUnique() {
        #expect(Set(MenuAction.all.map(\.id)).count == MenuAction.all.count)
    }

    @Test func legacyIDsStillDecode() {
        #expect(MenuAction(id: "copy.path") == .copyPath)
        #expect(MenuAction(id: "open.terminal") == .openInTerminal)
        #expect(MenuAction(id: "open.editor") == .openInEditor)
        #expect(MenuAction(id: "debug.selftest") == .agentSelfTest)
    }

    @Test(arguments: ["", "unknown", "copy.path.future", "new.file.future", "agent.status"])
    func unknownIDHasNoAction(id: String) {
        #expect(MenuAction(id: id) == nil)
    }
}

@Suite(.language(.simplifiedChinese))
struct AgentRequestTests {
    @Test func jsonRoundTrip() throws {
        let request = AgentRequest(
            action: MenuAction.openInTerminal.id,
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

    @Test func sidebarUsesClickedFolderInsteadOfCurrentDirectory() throws {
        // macOS 27 的侧边栏回调：paths 是被右键的位置，targetPath 是窗口当前目录。
        let request = AgentRequest(
            action: MenuAction.copyPath.id, context: .sidebar,
            paths: ["/Users/tester/MyData"], targetPath: "/Users/tester/Desktop"
        )
        #expect(request.subjectPaths == ["/Users/tester/MyData"])
        #expect(try PathFormatter.string(for: request.subjectPaths.map { URL(filePath: $0) }, format: .name) == "MyData")
    }

    @Test func sidebarUsesOnlyFirstLocation() {
        let request = AgentRequest(action: "x", context: .sidebar, paths: ["/MyData", "/other"], targetPath: "/Desktop")
        #expect(request.subjectPaths == ["/MyData"])
    }

    @Test func sidebarWithoutSelectionFallsBackToTarget() {
        let request = AgentRequest(action: "x", context: .sidebar, paths: [], targetPath: "/MyData")
        #expect(request.subjectPaths == ["/MyData"])
        let empty = AgentRequest(action: "x", context: .sidebar, paths: [], targetPath: nil)
        #expect(empty.subjectPaths.isEmpty)
    }

    @Test func fallsBackWhenSelectionIsEmpty() {
        let request = AgentRequest(action: "x", context: .toolbar, paths: [], targetPath: "/dir")
        #expect(request.subjectPaths == ["/dir"])
        let nothing = AgentRequest(action: "x", context: .items, paths: [], targetPath: nil)
        #expect(nothing.subjectPaths.isEmpty)
    }
}

@Suite(.language(.simplifiedChinese))
struct AgentResponseTests {
    @Test func oldResponsesWithoutStatusStillDecode() throws {
        let response = try JSONDecoder().decode(AgentResponse.self, from: Data(#"{"ok":true}"#.utf8))
        #expect(response == .success)
        #expect(response.status == nil)
    }

    @Test func statusRoundTrip() throws {
        let status = AgentRuntimeStatus(accessibilityTrusted: true, quickMenuActive: false, finderAutomation: .notDetermined)
        let response = AgentResponse(ok: true, status: status)
        let data = try JSONEncoder().encode(response)
        #expect(try JSONDecoder().decode(AgentResponse.self, from: data) == response)
    }

    @Test func statusWithoutAutomationFieldStillDecodes() throws {
        let json = #"{"ok":true,"status":{"accessibilityTrusted":true,"quickMenuActive":true}}"#
        let response = try JSONDecoder().decode(AgentResponse.self, from: Data(json.utf8))
        #expect(response.status?.finderAutomation == .unknown)
    }
}

@Suite(.language(.simplifiedChinese))
struct AgentCommandTests {
    @Test func commandsDoNotCollideWithMenuActions() {
        let commandIDs = Set(AgentCommand.allCases.map(\.rawValue))
        let actionIDs = Set(MenuAction.all.map(\.id))
        #expect(commandIDs.isDisjoint(with: actionIDs))
    }

    @Test func commandRequestCarriesNoFiles() {
        let request = AgentRequest(command: .status)
        #expect(request.action == "agent.status")
        #expect(request.subjectPaths.isEmpty)
    }
}

@Suite(.language(.simplifiedChinese))
struct CodeSigningTests {
    @Test func requirementListsAllIdentifiers() {
        let requirement = CodeSigning.requirement(teamID: "ABCDE12345", identifiers: ["com.a.App", "com.a.App.Ext"])
        #expect(requirement == #"anchor apple generic and certificate leaf[subject.OU] = "ABCDE12345" and (identifier "com.a.App" or identifier "com.a.App.Ext")"#)
    }
}
