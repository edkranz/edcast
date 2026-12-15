#!/usr/bin/env swift
// Rename a built app's text to TINYCAST_BRAND_NAME, leaving the string catalogs as upstream. FORK.md
import Foundation

let upstream = "Tinycast"
let environment = ProcessInfo.processInfo.environment

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("✗ apply-brand: \(message)\n".utf8))
    exit(1)
}

guard let brand = environment["TINYCAST_BRAND_NAME"], !brand.isEmpty, brand != upstream else { exit(0) }
let contents: URL
if let app = CommandLine.arguments.dropFirst().first {
    contents = URL(fileURLWithPath: app).appending(path: "Contents")
} else if let products = environment["TARGET_BUILD_DIR"], let folder = environment["CONTENTS_FOLDER_PATH"] {
    contents = URL(fileURLWithPath: products).appending(path: folder)
} else {
    fail("pass an .app, or run as a build phase")
}
let sourceRoot = environment["SRCROOT"].map(URL.init(fileURLWithPath:))
    ?? URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
let resources = contents.appending(path: "Resources")

func rebrand(_ value: Any) -> Any {
    switch value {
    case let text as String: text.replacingOccurrences(of: upstream, with: brand)
    case let dictionary as [String: Any]: dictionary.mapValues(rebrand)
    case let array as [Any]: array.map(rebrand)
    default: value
    }
}

func read(_ url: URL) -> [String: Any]? {
    guard let data = try? Data(contentsOf: url) else { return nil }
    guard let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
    else { fail("cannot parse \(url.path)") }
    return plist
}

func write(_ plist: [String: Any], to url: URL, format: PropertyListSerialization.PropertyListFormat) {
    do {
        try PropertyListSerialization.data(fromPropertyList: plist, format: format, options: 0)
            .write(to: url, options: .atomic)
    } catch {
        fail("cannot write \(url.path): \(error)")
    }
}

// A source-language string with no override is looked up by its key, which a table can't rename.
func catalogKeys(_ name: String) -> [String] {
    let url = sourceRoot.appending(path: "Tinycast/Resources/\(name).xcstrings")
    guard let data = try? Data(contentsOf: url),
        let catalog = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
        let strings = catalog["strings"] as? [String: Any]
    else { fail("cannot read \(url.path)") }
    return strings.keys.filter { $0.contains(upstream) }
}

let infoPlist = contents.appending(path: "Info.plist")
guard let info = read(infoPlist) else { fail("no Info.plist at \(infoPlist.path)") }
var renamed = rebrand(info) as! [String: Any]
// The file on disk keeps its name, and a Debug build's is "Tinycast Dev".
renamed["CFBundleExecutable"] = info["CFBundleExecutable"]
write(renamed, to: infoPlist, format: .xml)

let keysNamingUpstream = catalogKeys("Localizable")
let localizations = (try? FileManager.default.contentsOfDirectory(at: resources, includingPropertiesForKeys: nil))?
    .filter { $0.pathExtension == "lproj" } ?? []
for folder in localizations {
    for table in ["Localizable.strings", "Localizable.stringsdict", "InfoPlist.strings"] {
        let url = folder.appending(path: table)
        guard var strings = read(url) else { continue }
        strings = rebrand(strings) as! [String: Any]
        if table == "Localizable.strings" {
            let plurals = read(folder.appending(path: "Localizable.stringsdict")) ?? [:]
            for key in keysNamingUpstream where strings[key] == nil && plurals[key] == nil {
                strings[key] = rebrand(key)
            }
        }
        write(strings, to: url, format: .binary)
    }
}
print("✓ apply-brand: \(upstream) → \(brand) in \(localizations.count) localizations")
