import DSL
import HTML
import Path
import Primitives

public extension Site {
    /// How a site's pages become Markdown (D8). `content` gives a page's
    /// StructuredContent from its rendered document and the built tree (the
    /// HTML lift for pages still authored in the HTML DSL, a page's own
    /// content once it is authored as StructuredContent); the build lowers
    /// it with `StructuredContentMarkdown`, links through `directory`.
    struct MarkdownProjection:
        Sendable
    {
        public var directory: Site.Directory
        /// Given the document with its elements (`HTMLDocument.unsealed()`).
        public var content: @Sendable (HTMLDocument, Site.Page, ArtifactTree) -> StructuredContent

        public init(
            directory: Site.Directory,
            content: @escaping @Sendable (HTMLDocument, Site.Page, ArtifactTree) -> StructuredContent
        ) {
            self.directory = directory
            self.content = content
        }
    }
}

extension Site.Declaring {
    /// Whether `page` gets a Markdown alternate: the pages llms.txt and the
    /// sitemap list.
    static func projectsMarkdown(
        _ page: Site.Page
    ) -> Bool {
        page.listing == .listed
    }

    /// `{page}.md` for every projected page of the build, and
    /// `llms-full.txt` (title, description, then every page with its
    /// absolute URL, links absolute) when the site derives `llms.txt`.
    static func addMarkdown(
        _ projection: Site.MarkdownProjection,
        to tree: inout ArtifactTree,
        in environment: BuildEnvironment,
        llms: Bool,
        head: Site.Head?
    ) throws {
        var documents: [String: HTMLDocument] = [:]
        for entry in tree.entries {
            guard case .document(let document) = entry.artifact else { continue }
            let path = entry.path.rendered(asRootPath: true)
            documents[path.hasSuffix("/index.html") ? String(path.dropLast("index.html".count)) : path] = document
        }

        let base = canonicalBase.absoluteString
        let root = base.hasSuffix("/") ? String(base.dropLast()) : base
        let local = StructuredContentMarkdown(resolver: projection.directory.resolver(from: host))
        let absolute = StructuredContentMarkdown(resolver: projection.directory.resolver(from: host), base: root)

        let visible = pages(in: environment)
        var full: [String] = []
        for page in visible where projectsMarkdown(page) {
            guard let document = documents[page.href] else { continue }
            let content = projection.content(try document.unsealed(), page, tree)
            try tree.add(
                .text(local.markdown(content) + "\n"),
                as: .text(StandardPath(rawPath: String(page.markdownHref.dropFirst())))
            )
            full.append("Source: " + root + page.href + "\n\n" + absolute.markdown(content))
        }

        guard llms, !full.isEmpty else { return }
        let home = visible.first { $0.path.isEmpty }
        var text = "# \(head?.siteName ?? host)\n"
        if let description = head?.description ?? home?.summary, !description.isEmpty {
            text += "\n> \(description)\n"
        }
        text += "\n* * *\n\n" + full.joined(separator: "\n\n* * *\n\n") + "\n"
        try tree.add(.text(text), as: .text(StandardPath(rawPath: "llms-full.txt")))
    }
}
