import Constructors
import DSL
import Foundation
import Path
import TestFlows
import Writers

extension ConstructorsFlowSuite {
    static let artifactTreeSources =
        TestFlow(
            "artifact-tree-sources",
            title:
                "A source directory becomes assets and root files of the tree, served as they are",
            tags: [
                "constructors",
                "artifact-tree",
                "sources",
            ]
        ) {
            Step(
                "files keep their paths, variants of one image included; hidden files are skipped"
            ) {
                let root = FileManager.default.temporaryDirectory
                    .appendingPathComponent("constructors-sources-\(UUID().uuidString)")

                let files: [(String, String)] = [
                    ("assets/images/compressed/dog.jpg", "jpeg-bytes"),
                    ("assets/js/form.min.js", "console.log(1);"),
                    ("assets/images/compressed/dog.webp", "webp-bytes"),
                    ("assets/.DS_Store", "x"),
                    ("robots.txt", "User-agent: *\n"),
                    ("site.webmanifest", "{}"),
                ]
                for (path, contents) in files {
                    try FileWriter(root.appendingPathComponent(path)).write(contents, options: .overwriteWithoutBackup)
                }

                var tree = ArtifactTree()
                let added = try tree.addSources(root)

                try Expect.equal(added, 5, "sources.count")
                try Expect.equal(
                    tree.entries.map { $0.path.rendered(asRootPath: false) }.sorted(),
                    ["assets/images/compressed/dog.jpg", "assets/images/compressed/dog.webp", "assets/js/form.min.js", "robots.txt", "site.webmanifest"],
                    "sources.paths"
                )
                try Expect.equal(
                    String(decoding: try tree.bytes(for: .file(StandardPath(rawPath: "assets/images/compressed/dog.jpg"))), as: UTF8.self),
                    "jpeg-bytes",
                    "sources.asset-bytes"
                )
                try Expect.equal(
                    String(decoding: try tree.bytes(for: .file(StandardPath(rawPath: "robots.txt"))), as: UTF8.self),
                    "User-agent: *\n",
                    "sources.text"
                )
                try Expect.equal(
                    tree.href(for: .file(StandardPath(rawPath: "assets/js/form.min.js"))),
                    "/assets/js/form.min.js",
                    "sources.href"
                )
            }
        }
}
