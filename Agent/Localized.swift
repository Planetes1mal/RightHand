import RightHandKit
import SwiftUI

/// 后台服务自己的字符串。
///
/// SwiftUI 里本来就是 `LocalizedStringKey` 的字面量跟着环境里的 `\.locale` 走，不用经过这里；
/// 类型是 `String` 的文字（菜单、提醒框、通知、错误说明）都要经过这里，才会跟着固定的语言。
nonisolated func localized(_ key: String.LocalizationValue) -> String {
    Localization.string(key, bundle: .main)
}

extension View {
    /// 后台服务的每棵 SwiftUI 视图树都在根上调用：固定了语言时把它放进环境，字面量随之切换。
    func pinnedLanguage() -> some View {
        transformEnvironment(\.locale) { locale in
            if let pinned = Localization.language.locale { locale = pinned }
        }
    }
}
