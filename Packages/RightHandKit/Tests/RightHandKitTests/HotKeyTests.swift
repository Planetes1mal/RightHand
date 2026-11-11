import Foundation
import Testing
@testable import RightHandKit

@Suite(.language(.simplifiedChinese))
struct HotKeyTests {
    // 和 CGEventFlags / NSEvent.ModifierFlags 的原始位一致
    let capsLock: UInt64 = 1 << 16
    let shift: UInt64 = 1 << 17
    let control: UInt64 = 1 << 18
    let option: UInt64 = 1 << 19
    let command: UInt64 = 1 << 20
    let function: UInt64 = 1 << 23

    @Test func defaultIsControlOptionR() {
        #expect(HotKey.quickMenuDefault.displayString == "⌃⌥R")
        #expect(HotKey.quickMenuDefault.isValid)
    }

    @Test func modifiersFollowSystemOrder() {
        let hotKey = HotKey(keyCode: 0x01, modifiers: [.command, .shift, .option, .control], keyLabel: "S")
        #expect(hotKey.displayString == "⌃⌥⇧⌘S")
    }

    @Test func needsControlOptionOrCommand() {
        #expect(!HotKey(keyCode: 0x0F, modifiers: [], keyLabel: "R").isValid)
        #expect(!HotKey(keyCode: 0x0F, modifiers: [.shift], keyLabel: "R").isValid)
        #expect(HotKey(keyCode: 0x0F, modifiers: [.command], keyLabel: "R").isValid)
    }

    @Test func matchesIgnoringCapsLockAndFn() {
        let hotKey = HotKey.quickMenuDefault
        #expect(hotKey.matches(keyCode: 0x0F, eventFlags: control | option))
        #expect(hotKey.matches(keyCode: 0x0F, eventFlags: control | option | capsLock | function))
    }

    @Test func extraOrMissingModifierDoesNotMatch() {
        let hotKey = HotKey.quickMenuDefault
        #expect(!hotKey.matches(keyCode: 0x0F, eventFlags: control | option | shift))
        #expect(!hotKey.matches(keyCode: 0x0F, eventFlags: control))
        #expect(!hotKey.matches(keyCode: 0x0E, eventFlags: control | option))
    }

    @Test func specialKeyLabels() {
        #expect(HotKey.specialKeyLabel(for: 0x31) == "Space")
        #expect(HotKey.specialKeyLabel(for: 0x7A) == "F1")
        #expect(HotKey.specialKeyLabel(for: 0x0F) == nil)
    }

    @Test func codableRoundTrip() throws {
        let hotKey = HotKey(keyCode: 0x31, modifiers: [.control, .command], keyLabel: "Space")
        let data = try JSONEncoder().encode(hotKey)
        #expect(try JSONDecoder().decode(HotKey.self, from: data) == hotKey)
    }
}
