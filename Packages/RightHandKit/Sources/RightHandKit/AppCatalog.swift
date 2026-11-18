public enum AppCatalog {
    public static let terminals: [AppChoice] = [
        OpenWithSettings.defaultTerminal,
        AppChoice(bundleID: "com.googlecode.iterm2", name: "iTerm2"),
        AppChoice(bundleID: "com.mitchellh.ghostty", name: "Ghostty"),
        AppChoice(bundleID: "dev.warp.Warp-Stable", name: "Warp"),
    ]

    public static let editors: [AppChoice] = [
        OpenWithSettings.defaultEditor,
        AppChoice(bundleID: "com.microsoft.VSCodeInsiders", name: "VS Code Insiders"),
        AppChoice(bundleID: "com.todesktop.230313mzl4w4u92", name: "Cursor"),
        AppChoice(bundleID: "dev.zed.Zed", name: "Zed"),
        AppChoice(bundleID: "com.sublimetext.4", name: "Sublime Text"),
        AppChoice(bundleID: "com.apple.dt.Xcode", name: "Xcode"),
        AppChoice(bundleID: "com.panic.Nova", name: "Nova"),
        AppChoice(bundleID: "com.barebones.bbedit", name: "BBEdit"),
        AppChoice(bundleID: "abnerworks.Typora", name: "Typora"),
    ]
}
