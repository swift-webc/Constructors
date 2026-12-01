import Foundation
import Path

/// How an entry's URL relates to its bytes: the property a server reads to
/// choose a cache policy (`ArtifactTree.Entry.addressing`).
public enum ArtifactAddressing:
    Sendable,
    Hashable
{
    /// A stable URL whose bytes may change between builds (pages, plain
    /// asset paths, `robots.txt`): revalidate.
    case plain
    /// The URL carries a digest of the bytes (`site.3f9a1c2b7e.css`): the
    /// bytes at that URL never change, so they may be cached as
    /// `immutable`.
    case contentAddressed
}

/// What `addressAssetsByContent()` gives a content-addressed path.
public struct ArtifactContentAddressingPolicy:
    Sendable,
    Equatable
{
    /// File extensions (lowercase, no dot) that are assets: given a
    /// content-addressed copy.
    public var extensions: Set<String>
    /// Hex characters of SHA-256 in the path (1 to 64).
    public var digestLength: Int

    public init(
        extensions: Set<String> = Self.assetExtensions,
        digestLength: Int = 10
    ) {
        self.extensions = extensions
        self.digestLength = min(max(digestLength, 1), 64)
    }

    public static var standard: Self {
        .init()
    }

    /// Stylesheets, scripts, fonts, images and media. Not HTML, text,
    /// XML, JSON or web manifests: those keep their URL.
    public static let assetExtensions: Set<String> = [
        "css",
        "js", "mjs",
        "woff", "woff2", "ttf", "otf", "eot",
        "png", "jpg", "jpeg", "gif", "webp", "avif", "svg", "ico", "bmp",
        "mp4", "webm", "ogg", "mp3", "wav", "vtt",
    ]
}

/// What `addressAssetsByContent()` did.
public struct ArtifactContentAddressingReport:
    Sendable,
    Equatable
{
    /// Root-relative plain path → its content-addressed path, for every
    /// asset given one (`/assets/css/site.css` →
    /// `/assets/css/site.3f9a1c2b7e.css`).
    public let paths: [String: String]
    /// Plain paths (root-relative, sorted) of assets named in scripts (script
    /// files or inline `<script>`) but referenced by no HTML attribute and
    /// no CSS: their scripts load them at the plain path, which revalidates.
    /// Candidates for declared references.
    public let scriptOnly: [String]
}

public extension ArtifactTree {
    /// Gives every asset a content-addressed URL and rewrites the references
    /// the build can see to use it. Opt in, after the tree is complete
    /// (pages, sources, generated files): entries added afterwards are
    /// neither hashed nor rewritten.
    ///
    /// - **Assets** (`policy.extensions`: stylesheets, scripts, fonts,
    ///   images) get an additional entry at `name.<digest>.ext` next to the
    ///   plain one, keyed `.file(<that path>)` and marked
    ///   `addressing == .contentAddressed`. The digest is the first
    ///   `policy.digestLength` hex characters of SHA-256 over the bytes the
    ///   entry serves. The plain entry stays as it was (`.plain`), for
    ///   references the build can't see: strings in scripts, other sites,
    ///   old mails.
    /// - **Order:** fonts, images and scripts are hashed as they are (a
    ///   script's own string references are invisible, so it is not
    ///   rewritten); a stylesheet first has its `url()` and `@import`
    ///   references rewritten to the content-addressed paths, then is hashed
    ///   over those bytes, so a changed font changes the stylesheet's path
    ///   too. The plain stylesheet keeps its original bytes.
    /// - **HTML** (documents and `.html` sources) is never hashed and keeps
    ///   its URL; its references are rewritten in place (see
    ///   `AssetReferenceRewriting.html`), `?v=` queries dropped.
    /// - **Left alone:** absolute URLs (any scheme, the site's own host
    ///   included), `//host`, `data:`, `#fragment`-only references, paths the
    ///   tree has no asset for, `og:`/`twitter:` metadata, and `.text`
    ///   entries, XML, JSON and manifests.
    /// - Asset entries a profile with `hashesAssetNames` already planned at a
    ///   hashed path are marked `.contentAddressed` where they are.
    ///
    /// Deterministic: the same tree gives the same digests, paths and bytes.
    /// Running it again returns the first run's report.
    @discardableResult
    mutating func addressAssetsByContent(
        _ policy: ArtifactContentAddressingPolicy = .standard
    ) throws -> ArtifactContentAddressingReport {
        if let contentAddressing {
            return contentAddressing
        }

        let pass = ContentAddressingPass(tree: self, policy: policy)
        try pass.run()

        for index in pass.markedInPlace {
            let entry = entries[index]
            entries[index] = .init(
                key: entry.key,
                path: entry.path,
                artifact: entry.artifact,
                addressing: .contentAddressed
            )
        }

        for (index, bytes) in pass.rewrittenDocuments.sorted(by: { $0.key < $1.key }) {
            let entry = entries[index]
            entries[index] = .init(
                key: entry.key,
                path: entry.path,
                artifact: entry.artifact,
                addressing: entry.addressing,
                rewritten: bytes
            )
        }

        var paths: [String: String] = [:]
        for index in pass.candidates {
            guard let hashed = pass.hashed[index] else {
                continue
            }

            let plain = entries[index].path.rendered(asRootPath: false)
            try add(
                .asset(.bytes(hashed.bytes, extension: ContentAddressingPass.fileExtension(plain))),
                as: .file(StandardPath(rawPath: hashed.path)),
                addressing: .contentAddressed
            )
            paths["/" + plain] = "/" + hashed.path
        }

        cache = ArtifactBytesCache()

        let report = ArtifactContentAddressingReport(
            paths: paths,
            scriptOnly: pass.scriptOnly()
        )
        contentAddressing = report
        return report
    }
}

/// One run of `addressAssetsByContent()` over a finished tree.
final class ContentAddressingPass {
    struct Hashed {
        let digest: String
        /// The content-addressed path, no leading slash.
        let path: String
        let bytes: Data
    }

    let tree: ArtifactTree
    let policy: ArtifactContentAddressingPolicy

    /// Plain path (no leading slash) → entry index.
    private var indices: [String: Int] = [:]
    /// Entries given a content-addressed copy, in tree order.
    private(set) var candidates: [Int] = []
    private var candidateSet: Set<Int> = []
    private var documents: [Int] = []
    private(set) var markedInPlace: [Int] = []

    private(set) var hashed: [Int: Hashed] = [:]
    private var visiting: Set<Int> = []
    private(set) var rewrittenDocuments: [Int: Data] = [:]
    /// Plain paths some HTML or CSS reference was rewritten from.
    private var referenced: Set<String> = []
    /// Script files (by entry) and inline script bodies (no entry).
    private var scripts: [(owner: Int?, bytes: Data)] = []

    init(
        tree: ArtifactTree,
        policy: ArtifactContentAddressingPolicy
    ) {
        self.tree = tree
        self.policy = policy

        for (index, entry) in tree.entries.enumerated() {
            let path = entry.path.rendered(asRootPath: false)
            let ext = Self.fileExtension(path)
            indices[path] = index

            switch entry.key {
            case .document:
                documents.append(index)
            case .text:
                // generated text files: a stylesheet or script added as text
                // (a site's merged CSS, component runtimes) is an asset by its
                // extension; robots.txt, sitemap.xml, llms.txt have none of
                // the asset extensions and stay untouched
                if policy.extensions.contains(ext), ext != "html", ext != "htm" {
                    candidates.append(index)
                    candidateSet.insert(index)
                }
            case .asset where tree.profile.hashesAssetNames:
                markedInPlace.append(index)
            case .stylesheet, .script, .asset, .file:
                if ext == "html" || ext == "htm" {
                    documents.append(index)
                } else if policy.extensions.contains(ext) {
                    candidates.append(index)
                    candidateSet.insert(index)
                }
            }
        }
    }

    func run() throws {
        for index in candidates {
            _ = try hash(index)
        }

        for index in documents {
            let entry = tree.entries[index]
            let base = Self.directory(of: entry.path.rendered(asRootPath: false))
            let bytes = try tree.bytes(for: entry.key)

            let rewritten = try AssetReferenceRewriting.html(
                [UInt8](bytes),
                url: { [unowned self] in try self.rewrite($0, base: base) },
                root: { [unowned self] in try self.rewrite($0, base: nil) },
                script: { [unowned self] in self.scripts.append((nil, Data($0))) }
            )

            if let rewritten {
                rewrittenDocuments[index] = Data(rewritten)
            }
        }
    }

    /// The content-addressed copy of candidate `index`; nil while it is
    /// being hashed (a stylesheet import cycle: that reference stays plain).
    private func hash(
        _ index: Int
    ) throws -> Hashed? {
        if let done = hashed[index] {
            return done
        }
        guard !visiting.contains(index) else {
            return nil
        }
        visiting.insert(index)
        defer { visiting.remove(index) }

        let entry = tree.entries[index]
        let path = entry.path.rendered(asRootPath: false)
        var bytes = try tree.bytes(for: entry.key)

        if Self.fileExtension(path) == "css" {
            let base = Self.directory(of: path)
            if let rewritten = try AssetReferenceRewriting.css(
                [UInt8](bytes),
                resolve: { try self.rewrite($0, base: base) }
            ) {
                bytes = Data(rewritten)
            }
        } else if Self.fileExtension(path) == "js" || Self.fileExtension(path) == "mjs" {
            scripts.append((index, bytes))
        }

        let digest = ArtifactDigest.sha256Hex(bytes, length: policy.digestLength)
        let done = Hashed(
            digest: digest,
            path: AssetReferenceRewriting.inserting(digest, into: path),
            bytes: bytes
        )
        hashed[index] = done
        return done
    }

    /// A reference's content-addressed spelling, or nil to leave it.
    private func rewrite(
        _ raw: String,
        base: [String]?
    ) throws -> String? {
        try AssetReferenceRewriting.reference(raw, base: base) { path in
            guard let index = self.indices[path],
                  self.candidateSet.contains(index),
                  let hashed = try self.hash(index)
            else {
                return nil
            }
            self.referenced.insert(path)
            return hashed.digest
        }
    }

    /// Assets no HTML or CSS references, whose file name appears in a
    /// script.
    func scriptOnly() -> [String] {
        candidates.compactMap { index -> String? in
            let path = tree.entries[index].path.rendered(asRootPath: false)
            guard !referenced.contains(path),
                  let name = path.split(separator: "/").last,
                  let needle = name.data(using: .utf8)
            else {
                return nil
            }

            let named = scripts.contains { script in
                script.owner != index && script.bytes.range(of: needle) != nil
            }
            return named ? "/" + path : nil
        }
        .sorted()
    }

    static func fileExtension(
        _ path: String
    ) -> String {
        let name = path.split(separator: "/").last ?? ""
        guard let dot = name.lastIndex(of: "."), dot != name.startIndex else {
            return ""
        }
        return name[name.index(after: dot)...].lowercased()
    }

    /// `guide/index.html` → `["guide"]`.
    static func directory(
        of path: String
    ) -> [String] {
        path.split(separator: "/").dropLast().map(String.init)
    }
}
