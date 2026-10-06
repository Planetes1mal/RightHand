/// 快捷键：一个按键加若干修饰键。
public struct HotKey: Codable, Sendable, Equatable {
    public struct Modifiers: OptionSet, Codable, Sendable, Hashable {
        public let rawValue: UInt

        public init(rawValue: UInt) {
            self.rawValue = rawValue
        }

        // 取值和 NSEvent.ModifierFlags、CGEventFlags 里对应的位相同，可以直接按位转换
        public static let shift = Modifiers(rawValue: 1 << 17)
        public static let control = Modifiers(rawValue: 1 << 18)
        public static let option = Modifiers(rawValue: 1 << 19)
        public static let command = Modifiers(rawValue: 1 << 20)
        public static let all: Modifiers = [.shift, .control, .option, .command]

        /// 从 NSEvent.ModifierFlags 或 CGEventFlags 的原始值转换，只保留这四个修饰键，
        /// Caps Lock、Fn、数字小键盘等标志都忽略。
        public init(eventFlags: UInt64) {
            self.init(rawValue: UInt(eventFlags) & Modifiers.all.rawValue)
        }
    }

    /// 虚拟键码（kVK_*），和键盘布局无关
    public var keyCode: UInt16
    public var modifiers: Modifiers
    /// 录制时按键上的字符，只用来显示
    public var keyLabel: String

    public init(keyCode: UInt16, modifiers: Modifiers, keyLabel: String) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.keyLabel = keyLabel
    }

    /// 快捷键菜单的默认快捷键：⌃⌥R
    public static let quickMenuDefault = HotKey(keyCode: 0x0F, modifiers: [.control, .option], keyLabel: "R")

    /// 例如「⌃⌥R」。修饰键按系统惯例的顺序排列。
    public var displayString: String {
        var text = ""
        if modifiers.contains(.control) { text += "⌃" }
        if modifiers.contains(.option) { text += "⌥" }
        if modifiers.contains(.shift) { text += "⇧" }
        if modifiers.contains(.command) { text += "⌘" }
        return text + keyLabel
    }

    /// 至少要有 ⌃、⌥、⌘ 之一。只按字母或只加 ⇧ 会和正常打字冲突。
    public var isValid: Bool {
        !modifiers.isDisjoint(with: [.control, .option, .command])
    }

    /// 按下的键是否就是这个快捷键。修饰键必须完全一致，多按一个也不算。
    public func matches(keyCode: UInt16, eventFlags: UInt64) -> Bool {
        keyCode == self.keyCode && Modifiers(eventFlags: eventFlags) == modifiers
    }

    /// 特殊键的显示名称。普通字符键返回 nil，由调用方用按键上的字符。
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
