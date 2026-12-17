import Foundation

struct CatalogEntry: Equatable {
    let url: URL
    let name: String
    let bundleIdentifier: String?
}

enum AppCatalogDiscovery {
    static func displayName(for url: URL, fileManager: FileManager = .default) -> String {
        let displayed = fileManager.displayName(atPath: url.path)
        return displayed.hasSuffix(".app") ? String(displayed.dropLast(4)) : displayed
    }

    static func normalizedBundleIdentifier(for url: URL) -> String? {
        guard let identifier = Bundle(url: url)?.bundleIdentifier,
              !identifier.isEmpty else { return nil }
        return identifier.lowercased()
    }

    static func discover(
        roots: [URL],
        extraApps: [URL] = [],
        maximumDepth: Int = 3,
        excludedBundleNames: Set<String> = ["DellBar.app"],
        fileManager: FileManager = .default
    ) -> [CatalogEntry] {
        var candidates: [URL] = []

        func visit(_ directory: URL, depth: Int) {
            guard depth <= maximumDepth,
                  let children = try? fileManager.contentsOfDirectory(
                    at: directory,
                    includingPropertiesForKeys: [.isDirectoryKey, .isHiddenKey],
                    options: [.skipsPackageDescendants]
                  ) else { return }

            for child in children.sorted(by: { $0.path < $1.path }) {
                guard (try? child.resourceValues(forKeys: [.isHiddenKey]).isHidden) != true else { continue }
                if child.pathExtension == "app" {
                    if !excludedBundleNames.contains(child.lastPathComponent) {
                        candidates.append(child)
                    }
                    continue
                }
                guard depth < maximumDepth,
                      (try? child.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else { continue }
                visit(child, depth: depth + 1)
            }
        }

        for root in roots {
            visit(root, depth: 1)
        }
        candidates.append(contentsOf: extraApps.filter { fileManager.fileExists(atPath: $0.path) })

        var seenPaths = Set<String>()
        var seenBundles = Set<String>()
        var entries: [CatalogEntry] = []
        for candidate in candidates {
            let resolved = candidate.resolvingSymlinksInPath().standardizedFileURL
            let path = resolved.path
            let bundleIdentifier = normalizedBundleIdentifier(for: resolved)
            guard seenPaths.insert(path).inserted else { continue }
            if let bundleIdentifier, !seenBundles.insert(bundleIdentifier).inserted { continue }
            entries.append(CatalogEntry(url: resolved, name: displayName(for: resolved, fileManager: fileManager), bundleIdentifier: bundleIdentifier))
        }

        return entries.sorted {
            let comparison = $0.name.localizedStandardCompare($1.name)
            return comparison == .orderedSame ? $0.url.path < $1.url.path : comparison == .orderedAscending
        }
    }
}

enum AppCatalogSearch {
    private static let separators = CharacterSet(charactersIn: " -_./")

    private static func bestTier(in candidate: String, for query: String) -> Int? {
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        var searchStart = candidate.startIndex
        var best: Int?

        while searchStart < candidate.endIndex,
              let range = candidate.range(of: query, options: options, range: searchStart..<candidate.endIndex) {
            let tier: Int
            if range.lowerBound == candidate.startIndex {
                return 0
            } else {
                let prev = candidate[candidate.index(before: range.lowerBound)]
                let isWordStart = prev.unicodeScalars.allSatisfy { separators.contains($0) }
                tier = isWordStart ? 1 : 2
            }
            if best == nil || tier < best! {
                best = tier
            }
            searchStart = candidate.index(after: range.lowerBound)
        }
        return best
    }

    private static func sortAlphabetically(_ entries: [CatalogEntry]) -> [CatalogEntry] {
        entries.sorted {
            let comparison = $0.name.localizedStandardCompare($1.name)
            return comparison == .orderedSame ? $0.url.path < $1.url.path : comparison == .orderedAscending
        }
    }

    static func ranked(_ entries: [CatalogEntry], query: String) -> [CatalogEntry] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return sortAlphabetically(entries) }

        let scored: [(tier: Int, entry: CatalogEntry)] = entries.compactMap { entry in
            let bundleName = entry.url.deletingPathExtension().lastPathComponent
            let tiers = [entry.name, bundleName].compactMap { bestTier(in: $0, for: trimmed) }
            guard let minTier = tiers.min() else { return nil }
            return (minTier, entry)
        }

        return scored.sorted {
            if $0.tier != $1.tier { return $0.tier < $1.tier }
            let comparison = $0.entry.name.localizedStandardCompare($1.entry.name)
            return comparison == .orderedSame ? $0.entry.url.path < $1.entry.url.path : comparison == .orderedAscending
        }.map(\.entry)
    }
}

final class AppCatalog {
    typealias Loader = (_ roots: [URL], _ extraApps: [URL], _ maximumDepth: Int) -> [CatalogEntry]

    private let roots: [URL]
    private let extraApps: [URL]
    private let maximumDepth: Int
    private let fileManager: FileManager
    private let loader: Loader
    private var cachedEntries: [CatalogEntry]?

    init(
        roots: [URL],
        extraApps: [URL] = [],
        maximumDepth: Int = 3,
        fileManager: FileManager = .default,
        loader: Loader? = nil
    ) {
        self.roots = roots
        self.extraApps = extraApps
        self.maximumDepth = maximumDepth
        self.fileManager = fileManager
        self.loader = loader ?? { roots, extraApps, maxDepth in
            AppCatalogDiscovery.discover(roots: roots, extraApps: extraApps, maximumDepth: maxDepth, fileManager: fileManager)
        }
    }

    func entries() -> [CatalogEntry] {
        if let cachedEntries { return cachedEntries }
        let loaded = loader(roots, extraApps, maximumDepth)
        cachedEntries = loaded
        return loaded
    }

    func invalidate() {
        cachedEntries = nil
    }

    func mergedEntries(recent: [URL]) -> [CatalogEntry] {
        let base = entries()
        var seenPaths = Set(base.map { $0.url.resolvingSymlinksInPath().standardizedFileURL.path })
        var seenBundles = Set(base.compactMap(\.bundleIdentifier))
        var combined = base

        for url in recent {
            let resolved = url.resolvingSymlinksInPath().standardizedFileURL
            let path = resolved.path
            guard fileManager.fileExists(atPath: path) else { continue }
            let bundleIdentifier = AppCatalogDiscovery.normalizedBundleIdentifier(for: resolved)
            guard seenPaths.insert(path).inserted else { continue }
            if let bundleIdentifier, !seenBundles.insert(bundleIdentifier).inserted { continue }
            combined.append(CatalogEntry(
                url: resolved,
                name: AppCatalogDiscovery.displayName(for: resolved, fileManager: fileManager),
                bundleIdentifier: bundleIdentifier
            ))
        }

        return combined.sorted {
            let comparison = $0.name.localizedStandardCompare($1.name)
            return comparison == .orderedSame ? $0.url.path < $1.url.path : comparison == .orderedAscending
        }
    }

    func ranked(query: String, recent: [URL] = []) -> [CatalogEntry] {
        AppCatalogSearch.ranked(mergedEntries(recent: recent), query: query)
    }
}
