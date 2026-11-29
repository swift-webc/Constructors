import DSL
import Foundation
import IO
import Path
import Readers

public extension ArtifactTree {
    /// Adds a site's declared source files: everything under `directory`,
    /// served as it is. Files under `assets/` become assets keyed by their
    /// path there (`assets/images/logo.png` → `images/logo`), read when
    /// first needed; files outside it (`robots.txt`, `site.webmanifest`) are
    /// read as text and placed at their own path. Hidden files are skipped.
    /// Returns how many were added.
    @discardableResult
    mutating func addSources(
        _ directory: URL
    ) throws -> Int {
        let root = directory.standardizedFileURL
        let entries = try FileSystem.default.directory.entries(root, recursive: true)
            .filter { $0.kind == .file }
            .sorted { $0.url.path < $1.url.path }

        var added = 0

        for entry in entries {
            let relative = Self.relativePath(of: entry.url, under: root)
            guard !relative.isEmpty,
                  !relative.split(separator: "/").contains(where: { $0.hasPrefix(".") })
            else {
                continue
            }

            if relative.hasPrefix("assets/") {
                var key = String(relative.dropFirst("assets/".count))
                if let dot = key.lastIndex(of: "."), !key[dot...].contains("/") {
                    key = String(key[..<dot])
                }

                try add(
                    .asset(.file(entry.url)),
                    as: .asset(StructuredContent.AssetKey(rawValue: key))
                )
            } else {
                let text = try TextFileReader(entry.url).read().text
                try add(.text(text), as: .text(StandardPath(rawPath: relative)))
            }

            added += 1
        }

        return added
    }

    private static func relativePath(
        of url: URL,
        under root: URL
    ) -> String {
        let path = url.standardizedFileURL.path
        let base = root.path.hasSuffix("/") ? root.path : root.path + "/"
        return path.hasPrefix(base) ? String(path.dropFirst(base.count)) : ""
    }
}
