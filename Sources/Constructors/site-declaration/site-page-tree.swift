import FileTypes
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
    static func artifactTree(
        in environment: BuildEnvironment = .public,
        rendering: SiteRenderingPolicy = .init(),
        materialization: StaticSiteMaterializationPolicy = .init(),
        derived: Site.Derivations = .none,
        diagnostics: Site.Diagnostics? = nil,
        body: (Site.Page, RenderContext<Site.PageNode>) throws -> PageRenderOutput
    ) throws -> ArtifactTree {
        // the canonical base has one source: the declaration
        let organization = profile.map { $0.structuredData(base: canonicalBase).rendered(pretty: false) }

        var tree = try StaticSiteMaterializer(policy: materialization.with(canonicalBase: canonicalBase))
            .prepare(
                try render(
                    in: environment,
                    policy: rendering
                ) { page, context in
                    let output = try body(page, context)
                    let addsOrganization = organization != nil && (page.path.isEmpty || output.head.organization)
                    let addsNoindex = isNoindex(page, in: environment) && !output.head.noindex
                    let addsMarkdown = derived.markdown != nil && projectsMarkdown(page)
                    guard addsOrganization || addsNoindex || addsMarkdown else {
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
                    return PageRenderOutput(
                        document: output.document,
                        styles: output.styles,
                        scripts: output.scripts,
                        assets: output.assets,
                        head: head
                    )
                }
            )
            .tree

        if let markdown = derived.markdown {
            try addMarkdown(
                markdown,
                to: &tree,
                in: environment,
                llms: derived.llms != nil,
                head: materialization.integration.head
            )
        }

        for (path, contents) in derivedFiles(derived, in: environment, head: materialization.integration.head) {
            try tree.add(.text(contents), as: .text(path))
        }

        // errors fail the build; warnings and notices are for `diagnose`
        // on the finished tree (sources added)
        let findings = diagnose(tree, in: environment, settings: diagnostics ?? Self.diagnostics)
        if findings.contains(where: { $0.severity == .error }) {
            throw Site.DiagnosticsFailure(host: host, findings: findings)
        }

        // the inspector: this build's report, with the public build of the
        // same code beside it (what would block going live)
        if environment.has(.inspection), let inspection = derived.inspection {
            var plain = derived
            plain.inspection = nil
            let publicFindings: [Site.Diagnostic]
            do {
                let publicTree = try artifactTree(
                    in: .public,
                    rendering: rendering,
                    materialization: materialization,
                    derived: plain,
                    diagnostics: diagnostics,
                    body: body
                )
                publicFindings = diagnose(publicTree, in: .public, settings: diagnostics ?? Self.diagnostics)
            } catch let failure as Site.DiagnosticsFailure {
                publicFindings = failure.findings
            }

            try addInspection(
                inspection,
                report: buildReport(in: environment, findings: findings, publicFindings: publicFindings, tree: tree),
                to: &tree
            )
        }

        return tree
    }
}
