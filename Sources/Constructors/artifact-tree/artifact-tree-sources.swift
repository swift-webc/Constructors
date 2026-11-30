import DSL
import Foundation
import IO
import Path

public extension ArtifactTree {
    /// Adds a site's declared source files: everything under `directory`,
    /// served as it is at its own path (`assets/images/logo.png`,
    /// `robots.txt`), read when first needed. Hidden files are skipped.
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

            try add(.asset(.file(entry.url)), as: .file(StandardPath(rawPath: relative)))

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
