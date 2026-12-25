import FileTypes
import StructuredData
import Path
import Primitives

public extension Site {
    enum DeclarationError:
        Error,
        Sendable,
        Equatable
    {
        case missingRoot(host: String)
        case duplicatePath(host: String, path: String)
        /// A page whose parent path has no page.
        case orphan(host: String, path: String)
        case foreignPage(host: String, page: String)
        case unknownSite(String)
        case unknownPage(String)
        /// A page with an empty title.
        case emptyTitle(host: String, path: String)
    }
}

public extension Site {
    /// A declared page in the page graph: the bridge from `Site.Declaring` to
    /// Constructors' resolution and rendering.
    struct PageNode:
        PageGraphNode
    {
        public let page: Site.Page
        public let children: [Site.PageNode]

        public var identifier: Site.PageIdentifier {
            page.identifier
        }

        public var slug: PathSegment? {
            page.path.last.map { PathSegment($0) }
        }

        public var title: String {
            page.title
        }

        public var filetype: AnyFileType? {
            page.filetype
        }

        /// The presets the page is in; `isVisible(in:)` decides for any build.
        public var visibility: Set<BuildEnvironment> {
            Set(BuildEnvironment.presets.filter(isVisible))
        }

        public func isVisible(
            in environment: BuildEnvironment
        ) -> Bool {
            page.audience.included(in: environment)
        }
    }
}

public extension Site.Declaring {
    /// The page tree, nested by path.
    static func pageTree() throws -> Site.PageNode {
        var byPath: [[String]: Site.Page] = [:]

        for page in pages {
            guard page.host == host else {
                throw Site.DeclarationError.foreignPage(host: host, page: page.pageKey.rawValue)
            }
            guard !page.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw Site.DeclarationError.emptyTitle(host: host, path: page.href)
            }
            guard byPath[page.path] == nil else {
                throw Site.DeclarationError.duplicatePath(host: host, path: page.href)
            }
            byPath[page.path] = page
        }

        guard let root = byPath[[]] else {
            throw Site.DeclarationError.missingRoot(host: host)
        }

        for page in pages where !page.path.isEmpty {
            guard byPath[Array(page.path.dropLast())] != nil else {
                throw Site.DeclarationError.orphan(host: host, path: page.href)
            }
        }

        func node(_ page: Site.Page) -> Site.PageNode {
            Site.PageNode(
                page: page,
                children: pages
                    .filter { $0.path.count == page.path.count + 1 && Array($0.path.dropLast()) == page.path }
                    .map(node)
            )
        }

        return node(root)
    }

    static func pageGraph() throws -> PageGraph<Site.PageNode> {
        PageGraph(roots: [try pageTree()])
    }
}

public extension Site.Declaring {
    /// Renders every page visible in `environment` with `body`.
    static func render(
        in environment: BuildEnvironment = .public,
        policy: SiteRenderingPolicy = .init(),
        body: (Site.Page, RenderContext<Site.PageNode>) throws -> PageRenderOutput
    ) throws -> SiteRenderResult<Site.PageNode> {
        let projection = try pageGraph()
            .resolve()
            .project(in: environment)

        return try RenderContext(
            projection: projection,
            policy: policy
        )
        .renderSite { projected, context in
            try body(projected.page.page, context)
        }
    }

    /// The whole site as an `ArtifactTree`: render, materialize, plan, add
    /// the Markdown projection when `derived.markdown` is set (`{page}.md`
    /// linked from each listed page's head, `llms-full.txt`), and add the
    /// `derived` files (sitemap, robots, `llms.txt`). Pages that are
    /// unlisted, and every page of a build that isn't indexed, carry
    /// `noindex`. A diagnostics error (`diagnostics`) fails the build.
    ///
    /// Each page's body is rendered as it is made and its nodes let go
    /// (`SealedBody`); a check that reads elements calls `body` again for that
    /// page, so it must give the same page each time.
    static func artifactTree(
        in environment: BuildEnvironment = .public,
        rendering: SiteRenderingPolicy = .init(),
        materialization: StaticSiteMaterializationPolicy = .init(),
        derived: Site.Derivations = .none,
        diagnostics: Site.Diagnostics? = nil,
        body: @escaping @Sendable (Site.Page, RenderContext<Site.PageNode>) throws -> PageRenderOutput
    ) throws -> ArtifactTree {
        // the canonical base has one source: the declaration
        let organization = profile.map { $0.structuredData(base: canonicalBase).rendered() }
        let navigation = navigationTree(in: environment)

        var tree = try StaticSiteMaterializer(policy: materialization.with(canonicalBase: canonicalBase))
            .tree(
                try render(
                    in: environment,
                    policy: rendering
                ) { page, context in
                    var output = try body(page, context)
                    output = PageRenderOutput(
                        document: output.document.sealed(options: materialization.serialization.html) {
                            try body(page, context).document.body
                        },
                        styles: output.styles,
                        scripts: output.scripts,
                        assets: output.assets,
                        head: output.head
                    )
                    let addsOrganization = organization != nil && (page.path.isEmpty || output.head.organization)
                    let addsNoindex = isNoindex(page, in: environment) && !output.head.noindex
                    let addsMarkdown = derived.markdown != nil && hasMarkdown(page)
                    // breadcrumbs, lists and services from the declaration
                    let pageGraph = structuredData(for: page, navigation: navigation)?.rendered()
                    let website = materialization.integration.head.flatMap {
                        website(for: page, head: $0, written: output.head.structuredData)
                    }?.rendered()
                    guard addsOrganization || addsNoindex || addsMarkdown || pageGraph != nil || website != nil else {
                        return output
                    }
                    var head = output.head
                    if addsNoindex {
                        head.noindex = true
                    }
                    if addsMarkdown {
                        head.markdown = page.markdownHref
                    }
                    if addsOrganization, let organization {
                        head.structuredData.insert(organization, at: 0)
                    }
                    if let website {
                        head.structuredData.append(website)
                    }
                    if let pageGraph {
                        head.structuredData.append(pageGraph)
                    }
                    return PageRenderOutput(
                        document: output.document,
                        styles: output.styles,
                        scripts: output.scripts,
                        assets: output.assets,
                        head: head
                    )
                }
            )

        if let markdown = derived.markdown {
            try addMarkdown(
                markdown,
                to: &tree,
                in: environment,
                full: derived.llms?.full == true,
                head: materialization.integration.head
            )
        }

        for (path, contents) in derivedFiles(derived, in: environment, head: materialization.integration.head) {
            try tree.add(.text(contents), as: .text(path))
        }

        // errors fail the build; warnings and notices are for `diagnose`
        // on the finished tree (sources added)
        // the build rules only: the standards need the finished tree (sources
        // added), so a site's promoted standards gate in `inspected`
        let findings = diagnose(tree, in: environment, settings: diagnostics ?? Self.diagnostics, standards: false)
        if findings.contains(where: { $0.severity == .error }) {
            throw Site.DiagnosticsFailure(host: host, findings: findings)
        }

        return tree
    }
}
