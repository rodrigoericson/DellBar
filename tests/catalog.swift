import Foundation

let fm = FileManager.default
let root = fm.temporaryDirectory.appendingPathComponent("dellbar-catalog-test-\(UUID().uuidString)")
try! fm.createDirectory(at: root, withIntermediateDirectories: true)
defer { try? fm.removeItem(at: root) }

func makeDirectory(_ url: URL) {
    try! fm.createDirectory(at: url, withIntermediateDirectories: true)
}

func makeApp(_ url: URL, bundleIdentifier: String) {
    let contents = url.appendingPathComponent("Contents")
    makeDirectory(contents)
    let plist: NSDictionary = ["CFBundleIdentifier": bundleIdentifier]
    precondition(plist.write(to: contents.appendingPathComponent("Info.plist"), atomically: true))
}

let rootA = root.appendingPathComponent("RootA")
let rootB = root.appendingPathComponent("RootB")
makeDirectory(rootA)
makeDirectory(rootB)

let topApp = rootA.appendingPathComponent("Top.app")
let nestedApp = rootA.appendingPathComponent("Dev/Nested.app")
let deepApp = rootA.appendingPathComponent("Dev/Tools/Deep.app")
let tooDeepApp = rootA.appendingPathComponent("Dev/Tools/More/TooDeep.app")
let innerApp = nestedApp.appendingPathComponent("Contents/Helpers/Inner.app")
let dellBarApp = rootA.appendingPathComponent("DellBar.app")
let hiddenApp = rootA.appendingPathComponent(".Hidden/Secret.app")
let nestedCopy = rootB.appendingPathComponent("NestedCopy.app")
let finderStub = root.appendingPathComponent("Finder.app")

makeApp(topApp, bundleIdentifier: "com.example.top")
makeApp(nestedApp, bundleIdentifier: "com.example.nested")
makeApp(deepApp, bundleIdentifier: "com.example.deep")
makeApp(tooDeepApp, bundleIdentifier: "com.example.toodeep")
makeApp(innerApp, bundleIdentifier: "com.example.inner")
makeApp(dellBarApp, bundleIdentifier: "local.rodrigo.DellBar")
makeApp(hiddenApp, bundleIdentifier: "com.example.hidden")
makeApp(nestedCopy, bundleIdentifier: "COM.EXAMPLE.NESTED")
makeApp(finderStub, bundleIdentifier: "com.apple.finder")

let rootInexistente = root.appendingPathComponent("DoesNotExist")
let entries = AppCatalogDiscovery.discover(
    roots: [rootA, rootB, rootInexistente],
    extraApps: [finderStub]
)
let paths = Set(entries.map { $0.url.resolvingSymlinksInPath().standardizedFileURL.path })

precondition(paths.contains(topApp.resolvingSymlinksInPath().standardizedFileURL.path))
precondition(paths.contains(nestedApp.resolvingSymlinksInPath().standardizedFileURL.path))
precondition(paths.contains(deepApp.resolvingSymlinksInPath().standardizedFileURL.path))
precondition(!paths.contains(tooDeepApp.resolvingSymlinksInPath().standardizedFileURL.path))
precondition(!paths.contains(innerApp.resolvingSymlinksInPath().standardizedFileURL.path))
precondition(!paths.contains(dellBarApp.resolvingSymlinksInPath().standardizedFileURL.path))
precondition(!paths.contains(hiddenApp.resolvingSymlinksInPath().standardizedFileURL.path))
precondition(!paths.contains(nestedCopy.resolvingSymlinksInPath().standardizedFileURL.path))
precondition(paths.contains(finderStub.resolvingSymlinksInPath().standardizedFileURL.path))
precondition(entries.map(\.name).contains("Top"))
print("Catalog discovery tests passed: \(entries.count) entries")

let sample = [
    CatalogEntry(url: URL(fileURLWithPath: "/Applications/Musical.app"), name: "Musical", bundleIdentifier: nil),
    CatalogEntry(url: URL(fileURLWithPath: "/Applications/App Calendar.app"), name: "App Calendar", bundleIdentifier: nil),
    CatalogEntry(url: URL(fileURLWithPath: "/Applications/Calculator.app"), name: "Calculator", bundleIdentifier: nil),
    CatalogEntry(url: URL(fileURLWithPath: "/Applications/Notes.app"), name: "Notes", bundleIdentifier: nil),
    CatalogEntry(url: URL(fileURLWithPath: "/Applications/Localizacao.app"), name: "Localização", bundleIdentifier: nil),
    CatalogEntry(url: URL(fileURLWithPath: "/Applications/System Settings.app"), name: "Ajustes", bundleIdentifier: nil),
    CatalogEntry(url: URL(fileURLWithPath: "/Applications/B/Same.app"), name: "Same", bundleIdentifier: nil),
    CatalogEntry(url: URL(fileURLWithPath: "/Applications/A/Same.app"), name: "Same", bundleIdentifier: nil),
]
precondition(AppCatalogSearch.ranked(sample, query: "  CAL ").map(\.name) == ["Calculator", "App Calendar", "Localização", "Musical"])
precondition(AppCatalogSearch.ranked(sample, query: "localizacao").map(\.name) == ["Localização"])
precondition(AppCatalogSearch.ranked(sample, query: "settings").map(\.name) == ["Ajustes"])
precondition(AppCatalogSearch.ranked(sample, query: "same").map(\.url.path) == ["/Applications/A/Same.app", "/Applications/B/Same.app"])
precondition(AppCatalogSearch.ranked(sample, query: "xyz").isEmpty)
precondition(AppCatalogSearch.ranked(sample, query: "   ").map(\.name) == ["Ajustes", "App Calendar", "Calculator", "Localização", "Musical", "Notes", "Same", "Same"])
print("Catalog search tests passed")

let tempRoot = root.appendingPathComponent("CacheRoot")
let outsideDir = root.appendingPathComponent("Outside")
makeDirectory(tempRoot)
makeDirectory(outsideDir)
let earlyApp = tempRoot.appendingPathComponent("Early.app")
let lateApp = tempRoot.appendingPathComponent("Sub/Late.app")
let outsideRecentApp = outsideDir.appendingPathComponent("OutsideRecent.app")
let duplicateRecentApp = outsideDir.appendingPathComponent("EarlyDuplicate.app")
makeApp(earlyApp, bundleIdentifier: "com.example.early")
makeApp(outsideRecentApp, bundleIdentifier: "com.example.outsiderecent")
makeApp(duplicateRecentApp, bundleIdentifier: "com.example.early")

var scans = 0
let catalog = AppCatalog(roots: [tempRoot], extraApps: [finderStub]) { roots, extraApps, maxDepth in
    scans += 1
    return AppCatalogDiscovery.discover(roots: roots, extraApps: extraApps, maximumDepth: maxDepth)
}
let first = catalog.entries()
let second = catalog.entries()
precondition(scans == 1 && first == second)
makeApp(lateApp, bundleIdentifier: "com.example.late")
precondition(catalog.entries().count == first.count && scans == 1)
catalog.invalidate()
let reloaded = catalog.entries()
precondition(scans == 2 && reloaded.count == first.count + 1)
precondition(reloaded.contains(where: { $0.url.resolvingSymlinksInPath().standardizedFileURL.path == lateApp.resolvingSymlinksInPath().standardizedFileURL.path }))

let merged = catalog.mergedEntries(recent: [outsideRecentApp, first[0].url, duplicateRecentApp])
let earlyPath = first[0].url.resolvingSymlinksInPath().standardizedFileURL.path
let outsidePath = outsideRecentApp.resolvingSymlinksInPath().standardizedFileURL.path
let earlyMatches = merged.filter { $0.url.resolvingSymlinksInPath().standardizedFileURL.path == earlyPath }
precondition(earlyMatches.count == 1)
let sameBundle = merged.filter { $0.bundleIdentifier == "com.example.early" }
precondition(sameBundle.count == 1)
let outsideFound = merged.contains { $0.url.resolvingSymlinksInPath().standardizedFileURL.path == outsidePath }
precondition(outsideFound)
let topRankedPath = catalog.ranked(query: "out", recent: [outsideRecentApp]).first?.url.resolvingSymlinksInPath().standardizedFileURL.path
precondition(topRankedPath == outsidePath)
print("Catalog cache tests passed")

