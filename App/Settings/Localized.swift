import RightHandKit
import SwiftUI

nonisolated func localized(_ key: String.LocalizationValue) -> String {
    Localization.string(key, bundle: .main)
}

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
