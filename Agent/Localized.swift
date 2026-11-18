import RightHandKit
import SwiftUI

nonisolated func localized(_ key: String.LocalizationValue) -> String {
    Localization.string(key, bundle: .main)
}

extension View {
    func pinnedLanguage() -> some View {
        transformEnvironment(\.locale) { locale in
            if let pinned = Localization.language.locale { locale = pinned }
        }
    }
}
