import Foundation
import Synchronization

/// 界面语言。`system` 跟随系统；另外两项把设置 App、后台服务和访达扩展都固定在这门语言上。
///
/// 系统设置里按 App 指定的语言管不到后台服务和访达扩展，所以放在共享配置里。
public enum AppLanguage: String, Codable, Sendable, CaseIterable {
    case system
    case simplifiedChinese = "zh-Hans"
    case english = "en"

    /// SwiftUI 的 `\.locale` 环境值；跟随系统时为 nil，不改环境。
    public var locale: Locale? {
        self == .system ? nil : Locale(identifier: rawValue)
    }
}

/// 进程内当前的界面语言，以及按它取字符串的入口。键是中文原文，译文在各自的 String Catalog 里。
public enum Localization {
    private static let processLanguage = Mutex(AppLanguage.system)

    /// 只在当前任务里生效的语言，优先于进程级的设置。单元测试用它固定语言，并行时互不干扰。
    @TaskLocal public static var taskLanguage: AppLanguage?

    /// 进程级的语言。访达扩展和 XPC 队列不在主线程上，读写都加锁。
    public static var language: AppLanguage {
        get { processLanguage.withLock { $0 } }
        set { processLanguage.withLock { $0 = newValue } }
    }

    /// 固定了语言时读 `bundle` 里对应的 `.lproj`，跟随系统时按系统的规则解析。
    public static func string(_ key: String.LocalizationValue, bundle: Bundle) -> String {
        let language = taskLanguage ?? self.language
        guard let locale = language.locale else { return String(localized: key, bundle: bundle) }
        if let path = bundle.path(forResource: language.rawValue, ofType: "lproj"), let table = Bundle(path: path) {
            return String(localized: key, bundle: table, locale: locale)
        }
        // 包里没有这门语言的资源：查一张不存在的表，得到填好参数的中文原文，不落到系统语言上。
        return String(localized: key, table: "RightHandSourceLanguage", bundle: bundle, locale: locale)
    }
}

/// RightHandKit 自己的字符串。
func localized(_ key: String.LocalizationValue) -> String {
    Localization.string(key, bundle: .kit)
}

private final class KitBundleMarker {}

extension Bundle {
    /// 包的资源包。SwiftPM 生成的 `Bundle.module` 找不到资源包时会直接崩溃；
    /// 这里找不到就退回主包，只是查不到译文、显示中文原文。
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
