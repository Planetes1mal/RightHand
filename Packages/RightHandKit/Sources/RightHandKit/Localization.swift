import Foundation
import Synchronization

public enum AppLanguage: String, Codable, Sendable, CaseIterable {
    case system
    case simplifiedChinese = "zh-Hans"
    case english = "en"

    public var locale: Locale? {
        self == .system ? nil : Locale(identifier: rawValue)
    }
}

public enum Localization {
    private static let processLanguage = Mutex(AppLanguage.system)

    @TaskLocal public static var taskLanguage: AppLanguage?

    public static var language: AppLanguage {
        get { processLanguage.withLock { $0 } }
        set { processLanguage.withLock { $0 = newValue } }
    }

    public static func string(_ key: String.LocalizationValue, bundle: Bundle) -> String {
        let language = taskLanguage ?? self.language
        guard let locale = language.locale else { return String(localized: key, bundle: bundle) }
        if let path = bundle.path(forResource: language.rawValue, ofType: "lproj"), let table = Bundle(path: path) {
            return String(localized: key, bundle: table, locale: locale)
        }
        return String(localized: key, table: "RightHandSourceLanguage", bundle: bundle, locale: locale)
    }
}

func localized(_ key: String.LocalizationValue) -> String {
    Localization.string(key, bundle: .kit)
}

private final class KitBundleMarker {}

extension Bundle {
    static let kit: Bundle = {
        let roots = [Bundle.main.resourceURL, Bundle(for: KitBundleMarker.self).resourceURL, Bundle.main.bundleURL]
        for root in roots {
            if let url = root?.appending(path: "RightHandKit_RightHandKit.bundle"), let bundle = Bundle(url: url) {
                return bundle
            }
        }
        return .main
    }()
}
