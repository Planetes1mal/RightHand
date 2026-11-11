import RightHandKit
import SwiftUI

/// 设置 App 自己的字符串。
///
/// SwiftUI 里本来就是 `LocalizedStringKey` 的字面量（`Text("…")`、`Button("…")`、`.help("…")` 等）
/// 跟着环境里的 `\.locale` 走，不用经过这里；类型是 `String` 的文字都要经过这里，才会跟着固定的语言。
nonisolated func localized(_ key: String.LocalizationValue) -> String {
    Localization.string(key, bundle: .main)
}

/// 每棵宿主视图树的根。固定了语言时把它放进环境，字面量随之切换；
/// 语言一变整棵树重建，已经取过的 `String` 标题也跟着更新。
struct LanguageRoot<Content: View>: View {
    @Environment(AppModel.self) private var model
    @ViewBuilder let content: Content

    var body: some View {
        let language = model.config.language
        content
            .transformEnvironment(\.locale) { locale in
                if let pinned = language.locale { locale = pinned }
            }
            .id(language)
    }
}
