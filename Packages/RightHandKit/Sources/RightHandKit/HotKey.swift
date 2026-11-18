public struct HotKey: Codable, Sendable, Equatable {
    public struct Modifiers: OptionSet, Codable, Sendable, Hashable {
        public let rawValue: UInt

        public init(rawValue: UInt) {
            self.rawValue = rawValue
        }

        public static let shift = Modifiers(rawValue: 1 << 17)
        public static let control = Modifiers(rawValue: 1 << 18)
        public static let option = Modifiers(rawValue: 1 << 19)
        public static let command = Modifiers(rawValue: 1 << 20)
        public static let all: Modifiers = [.shift, .control, .option, .command]

        public init(eventFlags: UInt64) {
            self.init(rawValue: UInt(eventFlags) & Modifiers.all.rawValue)
        }
    }

    public var keyCode: UInt16
    public var modifiers: Modifiers
    public var keyLabel: String

    public init(keyCode: UInt16, modifiers: Modifiers, keyLabel: String) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.keyLabel = keyLabel
    }

    public static let quickMenuDefault = HotKey(keyCode: 0x0F, modifiers: [.control, .option], keyLabel: "R")

    public var displayString: String {
        var text = ""
        if modifiers.contains(.control) { text += "⌃" }
        if modifiers.contains(.option) { text += "⌥" }
        if modifiers.contains(.shift) { text += "⇧" }
        if modifiers.contains(.command) { text += "⌘" }
        return text + keyLabel
    }

    public var isValid: Bool {
        !modifiers.isDisjoint(with: [.control, .option, .command])
    }

    public func matches(keyCode: UInt16, eventFlags: UInt64) -> Bool {
        keyCode == self.keyCode && Modifiers(eventFlags: eventFlags) == modifiers
    }

    public static func specialKeyLabel(for keyCode: UInt16) -> String? {
        switch keyCode {
        case 0x31: "Space"
        case 0x24: "↩"
        case 0x4C: "⌤"
        case 0x30: "⇥"
        case 0x33: "⌫"
        case 0x75: "⌦"
        case 0x35: "⎋"
        case 0x7B: "←"
        case 0x7C: "→"
        case 0x7D: "↓"
        case 0x7E: "↑"
        case 0x73: "↖"
        case 0x77: "↘"
        case 0x74: "⇞"
        case 0x79: "⇟"
        case 0x7A: "F1"
        case 0x78: "F2"
        case 0x63: "F3"
        case 0x76: "F4"
        case 0x60: "F5"
        case 0x61: "F6"
        case 0x62: "F7"
        case 0x64: "F8"
        case 0x65: "F9"
        case 0x6D: "F10"
        case 0x67: "F11"
        case 0x6F: "F12"
        default: nil
        }
    }
}
