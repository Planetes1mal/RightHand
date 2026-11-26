import Foundation

let sourceLanguage = "zh-Hans"
let translation = "en"
let configuration = CommandLine.arguments.dropFirst().first ?? "Debug"
let repo = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
let intermediates = repo.appending(path: "build/DerivedData.noindex/Build/Intermediates.noindex")

let catalogs: [(sources: String, catalog: String)] = [
    ("App/", "App/Localizable.xcstrings"),
    ("Agent/", "Agent/Localizable.xcstrings"),
    ("FinderExtension/", "FinderExtension/Localizable.xcstrings"),
    ("Packages/RightHandKit/Sources/", "Packages/RightHandKit/Sources/RightHandKit/Resources/Localizable.xcstrings"),
]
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


var extracted: [String: Set<String>] = [:]
var builtSources: [String: Int] = [:]
let enumerator = FileManager.default.enumerator(at: intermediates, includingPropertiesForKeys: nil)
while let file = enumerator?.nextObject() as? URL {
    guard file.pathExtension == "stringsdata", file.pathComponents.contains(configuration),
          let data = json(at: file), let source = data["source"] as? String,
          source.hasPrefix(repo.path + "/") else { continue }
    let relative = String(source.dropFirst(repo.path.count + 1))
    guard FileManager.default.fileExists(atPath: source),
          let catalog = catalogs.first(where: { relative.hasPrefix($0.sources) })?.catalog else { continue }
    builtSources[catalog, default: 0] += 1
    let compiledAt = ["o", "swiftdeps"].compactMap { suffix in
        modificationDate(file.deletingPathExtension().appendingPathExtension(suffix))
    }.max()
    if let compiledAt, let edited = modificationDate(URL(filePath: source)), edited > compiledAt {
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


for (plist, catalog) in infoPlists {
    print(catalog)
    guard let plistData = try? Data(contentsOf: repo.appending(path: plist)),
          let info = (try? PropertyListSerialization.propertyList(from: plistData, format: nil)) as? [String: Any],
          let strings = json(at: repo.appending(path: catalog))?["strings"] as? [String: Any] else {
        fail("读不了 \(plist) 或这份 Catalog")
        continue
    }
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
