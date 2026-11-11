// 核对 String Catalog 和构建时编译器抽出的界面文字。
// 用法：先 scripts/build.sh，再 swift scripts/check-localization.swift [Debug|Release]
//
// 手写的 String Catalog 里，键和编译器抽出的对不上时不会报错，运行时悄悄显示中文原文。
// 这里读构建留在 build/DerivedData.noindex 里的 .stringsdata，逐个 target 核对：
//   缺失      代码里有、Catalog 里没有的键                      → 失败
//   未翻译    Catalog 里没有可用的英文译文                      → 失败
//   参数不符  英文译文的格式参数和键对不上（运行时会错位或崩溃）  → 失败
//   过期      Catalog 里有、构建已经不再抽出的键                → 只列出
// 另外核对 Info.plist 里的用途说明和显示名称在 InfoPlist.xcstrings 里中英文都有。
// 编译器看不到的地方它管不了：传给 String 参数、又没经过 localized(…) 的中文字面量，要另外在源码里搜。
import Foundation

let sourceLanguage = "zh-Hans"
let translation = "en"
let configuration = CommandLine.arguments.dropFirst().first ?? "Debug"
let repo = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
let intermediates = repo.appending(path: "build/DerivedData.noindex/Build/Intermediates.noindex")

/// 源文件所在的目录 → 管它的 Catalog。
let catalogs: [(sources: String, catalog: String)] = [
    ("App/", "App/Localizable.xcstrings"),
    ("Agent/", "Agent/Localizable.xcstrings"),
    ("FinderExtension/", "FinderExtension/Localizable.xcstrings"),
    ("Packages/RightHandKit/Sources/", "Packages/RightHandKit/Sources/RightHandKit/Resources/Localizable.xcstrings"),
]
/// Info.plist → 它的 InfoPlist.xcstrings。用途说明和显示名称都要有两种语言。
let infoPlists: [(plist: String, catalog: String)] = [
    ("App/Info.plist", "App/InfoPlist.xcstrings"),
    ("Agent/Info.plist", "Agent/InfoPlist.xcstrings"),
    ("FinderExtension/Info.plist", "FinderExtension/InfoPlist.xcstrings"),
]

var failed = false
func fail(_ message: String) {
    failed = true
    print("  ✘ \(message)")
}

func json(at url: URL) -> [String: Any]? {
    guard let data = try? Data(contentsOf: url) else { return nil }
    return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
}

func modificationDate(_ url: URL) -> Date? {
    (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
}

/// 一条译文可用的文字：普通译文一条，按数量变化的译文每种形式一条。没有可用译文时为空。
func values(of localization: Any?) -> [String] {
    guard let localization = localization as? [String: Any] else { return [] }
    func value(_ unit: Any?) -> String? {
        guard let unit = (unit as? [String: Any])?["stringUnit"] as? [String: Any],
              unit["state"] as? String == "translated", let value = unit["value"] as? String, !value.isEmpty else { return nil }
        return value
    }
    if let single = value(localization) { return [single] }
    guard let plural = (localization["variations"] as? [String: Any])?["plural"] as? [String: Any],
          plural["other"] != nil else { return [] }
    let forms = plural.values.map(value)
    return forms.contains { $0 == nil } ? [] : forms.compactMap { $0 }
}

/// 格式参数的类型，按参数位置排列。`%1$@` 这样带位置的写法按位置放，其余按出现顺序。
func arguments(in format: String) -> [String] {
    let pattern = #/%(?:(\d+)\$)?([@dDuUxXoOfeEgGcCsSpaAF]|l{1,2}[dux]|[hqLztj][dux])/#
    var positional: [Int: String] = [:]
    var sequential: [String] = []
    for match in format.replacing("%%", with: "").matches(of: pattern) {
        if let position = match.1.flatMap({ Int($0) }) { positional[position] = String(match.2) }
        else { sequential.append(String(match.2)) }
    }
    return positional.isEmpty ? sequential : positional.keys.sorted().map { positional[$0]! }
}

// MARK: - 读 .stringsdata

var extracted: [String: Set<String>] = [:]
var builtSources: [String: Int] = [:]
let enumerator = FileManager.default.enumerator(at: intermediates, includingPropertiesForKeys: nil)
while let file = enumerator?.nextObject() as? URL {
    guard file.pathExtension == "stringsdata", file.pathComponents.contains(configuration),
          let data = json(at: file), let source = data["source"] as? String,
          source.hasPrefix(repo.path + "/") else { continue }
    let relative = String(source.dropFirst(repo.path.count + 1))
    // 中间产物里会留着已经删掉的源文件的记录，跳过。
    guard FileManager.default.fileExists(atPath: source),
          let catalog = catalogs.first(where: { relative.hasPrefix($0.sources) })?.catalog else { continue }
    builtSources[catalog, default: 0] += 1
    // 内容没变时编译器不重写 .stringsdata，所以拿同名的目标文件判断这个源文件有没有在构建之后改过。
    let object = file.deletingPathExtension().appendingPathExtension("o")
    if let built = modificationDate(object), let edited = modificationDate(URL(filePath: source)), edited > built {
        print("✘ \(relative) 在上次构建之后改过，先重新运行 scripts/build.sh")
        failed = true
    }
    for (table, entries) in data["tables"] as? [String: Any] ?? [:] {
        let keys = (entries as? [[String: Any]] ?? []).compactMap { $0["key"] as? String }
        if table != "Localizable", !keys.isEmpty {
            print("✘ \(relative) 用了没有 Catalog 的表「\(table)」")
            failed = true
            continue
        }
        extracted[catalog, default: []].formUnion(keys)
    }
}

// MARK: - 核对 Localizable.xcstrings

var totals = (extracted: 0, missing: 0, untranslated: 0, mismatched: 0, stale: 0)
for (_, catalog) in catalogs {
    print(catalog)
    guard builtSources[catalog] != nil else {
        fail("没有找到这个 target 的 .stringsdata（\(configuration)），先运行 scripts/build.sh")
        continue
    }
    guard let data = json(at: repo.appending(path: catalog)), let strings = data["strings"] as? [String: Any] else {
        fail("读不了这份 Catalog")
        continue
    }
    if data["sourceLanguage"] as? String != sourceLanguage { fail("源语言不是 \(sourceLanguage)") }
    func localizations(_ key: String) -> [String: Any] {
        (strings[key] as? [String: Any])?["localizations"] as? [String: Any] ?? [:]
    }
    let keys = extracted[catalog] ?? []
    let missing = keys.filter { strings[$0] == nil }.sorted()
    let untranslated = keys.filter { strings[$0] != nil && values(of: localizations($0)[translation]).isEmpty }.sorted()
    let mismatched = keys.filter { key in
        values(of: localizations(key)[translation]).contains { arguments(in: $0) != arguments(in: key) }
    }.sorted()
    let stale = strings.keys.filter { !keys.contains($0) }.sorted()
    missing.forEach { fail("缺失：\($0.debugDescription)") }
    untranslated.forEach { fail("未翻译：\($0.debugDescription)") }
    mismatched.forEach { fail("参数不符：\($0.debugDescription)") }
    stale.forEach { print("  · 过期：\($0.debugDescription)") }
    // 一条写明的中文都没有时，编译出来的包里没有 zh-Hans.lproj：
    // 跟随系统的中文用户会看到英文，固定成中文时也只能靠兜底。
    if !strings.keys.contains(where: { !values(of: localizations($0)[sourceLanguage]).isEmpty }) {
        fail("没有一条写明的 \(sourceLanguage) 文字，编译后不会有 \(sourceLanguage).lproj")
    }
    print("  抽出 \(keys.count)，缺失 \(missing.count)，未翻译 \(untranslated.count)，参数不符 \(mismatched.count)，过期 \(stale.count)")
    totals.extracted += keys.count
    totals.missing += missing.count
    totals.untranslated += untranslated.count
    totals.mismatched += mismatched.count
    totals.stale += stale.count
}

// MARK: - 核对 InfoPlist.xcstrings

for (plist, catalog) in infoPlists {
    print(catalog)
    guard let plistData = try? Data(contentsOf: repo.appending(path: plist)),
          let info = (try? PropertyListSerialization.propertyList(from: plistData, format: nil)) as? [String: Any],
          let strings = json(at: repo.appending(path: catalog))?["strings"] as? [String: Any] else {
        fail("读不了 \(plist) 或这份 Catalog")
        continue
    }
    // 显示名称来自构建设置 INFOPLIST_KEY_CFBundleDisplayName，不在 Info.plist 文件里。
    let required = Set(info.keys.filter { $0.hasSuffix("UsageDescription") } + ["CFBundleDisplayName"])
    for key in required.sorted() {
        let localizations = (strings[key] as? [String: Any])?["localizations"] as? [String: Any] ?? [:]
        for language in [sourceLanguage, translation] where values(of: localizations[language]).isEmpty {
            fail("\(key) 没有 \(language) 的文字")
        }
    }
    strings.keys.filter { !required.contains($0) }.sorted().forEach { print("  · 过期：\($0)") }
    print("  需要 \(required.count) 项")
}

print("合计：抽出 \(totals.extracted)，缺失 \(totals.missing)，未翻译 \(totals.untranslated)，参数不符 \(totals.mismatched)，过期 \(totals.stale)")
exit(failed ? 1 : 0)
