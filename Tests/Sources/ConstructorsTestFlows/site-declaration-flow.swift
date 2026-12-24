import CSS
import Constructors
import DSL
import Foundation
import HTML
import Primitives
import TestFlows

private enum FixtureHome: Site.Declaring {
    static let host = "fixture.example"

    static let home = Site.Page(FixtureHome.self, path: [], title: "Fixture")

    enum Offer {
        static let index = Site.Page(FixtureHome.self, path: ["offer"], title: "Offer", summary: "What we offer")
        static let consult = Site.Page(FixtureHome.self, path: ["offer", "consult"], title: "Consult")
    }

    static var pages: [Site.Page] {
        [home, Offer.index, Offer.consult]
    }
}

private enum FixtureDocs: Site.Declaring {
    static let host = "docs.fixture.example"

    static let home = Site.Page(FixtureDocs.self, path: [], title: "Docs")
    static let basics = Site.Page(FixtureDocs.self, path: ["basics"], title: "Basics", summary: "Start here")

    static var pages: [Site.Page] {
        [home, basics]
    }
}

private enum FixtureOrphan: Site.Declaring {
    static let host = "orphan.example"
    static var pages: [Site.Page] {
        [
            Site.Page(FixtureOrphan.self, path: [], title: "Root"),
            Site.Page(FixtureOrphan.self, path: ["a", "b"], title: "Orphan"),
        ]
    }
}

/// File pages: the `.html` URLs an existing site keeps.
private enum FixtureEmptyTitle: Site.Declaring {
    static let host = "empty.example"

    static var pages: [Site.Page] {
        [
            Site.Page(FixtureEmptyTitle.self, path: [], title: "Home"),
            Site.Page(FixtureEmptyTitle.self, path: ["blank"], title: "  "),
        ]
    }
}

private enum FixtureDerived: Site.Declaring {
    static let host = "derived.example"

    static let home = Site.Page(FixtureDerived.self, path: [], title: "Derived", summary: "A site with derived files")
    static let about = Site.Page(FixtureDerived.self, path: ["about"], title: "About", summary: "Who we are", file: .text(.html))
    static let mail = Site.Page(FixtureDerived.self, path: ["mail"], title: "Mail", listing: .unlisted, file: .text(.html))
    static let offer = Site.Page(FixtureDerived.self, path: ["offer"], title: "Offer", summary: "What we offer")
    static let consult = Site.Page(FixtureDerived.self, path: ["offer", "consult"], title: "Consult & more")
    static let draft = Site.Page(FixtureDerived.self, path: ["offer", "draft"], title: "Draft", audience: .internal)

    static var pages: [Site.Page] {
        [home, about, mail, offer, consult, draft]
    }
}

/// A site unlisted as a whole: its pages say nothing about it.
private enum FixtureClosed: Site.Declaring {
    static let host = "closed.example"
    static let listing: Site.Listing = .unlisted

    static let home = Site.Page(FixtureClosed.self, path: [], title: "Closed", summary: "Signed in only")
    static let account = Site.Page(FixtureClosed.self, path: ["account"], title: "Account", summary: "Yours", kind: .hub)

    static var pages: [Site.Page] {
        [home, account]
    }
}

/// A site with public pages too small to be found on their own.
private enum FixtureLinked: Site.Declaring {
    static let host = "linked.example"

    static let home = Site.Page(FixtureLinked.self, path: [], title: "Linked", summary: "Chapters and their notes")
    static let note = Site.Page(FixtureLinked.self, path: ["note"], title: "Note", listing: .linked)
    static let hidden = Site.Page(FixtureLinked.self, path: ["hidden"], title: "Hidden", listing: .unlisted)

    static var pages: [Site.Page] {
        [home, note, hidden]
    }
}

private enum FixtureFiles: Site.Declaring {
    static let host = "files.example"

    static let home = Site.Page(FixtureFiles.self, path: [], title: "Files")
    static let contact = Site.Page(FixtureFiles.self, path: ["contact"], title: "Contact", file: .text(.html))
    static let offer = Site.Page(FixtureFiles.self, path: ["offer"], title: "Offer")
    static let reactivity = Site.Page(FixtureFiles.self, path: ["offer", "reactivity"], title: "Reactivity", file: .text(.html))
    static let draft = Site.Page(FixtureFiles.self, path: ["draft"], title: "Draft", audience: .internal)

    static var pages: [Site.Page] {
        [home, contact, offer, reactivity, draft]
    }
}

extension ConstructorsFlowSuite {
    static let siteDeclaration =
        TestFlow(
            "site-declaration",
            title:
                "Declared sites form page trees and resolve typed links within and across sites",
            tags: [
                "constructors",
                "site",
                "declaration",
            ]
        ) {
            Step(
                "pages nest by path"
            ) {
                let tree = try FixtureHome.pageTree()

                try Expect.equal(tree.identifier.rawValue, "index", "site.tree.root")
                try Expect.equal(tree.children.map(\.identifier.rawValue), ["offer"], "site.tree.children")
                try Expect.equal(tree.children.first?.children.map(\.identifier.rawValue), ["offer.consult"], "site.tree.grandchildren")
                try Expect.equal(FixtureHome.Offer.consult.href, "/offer/consult/", "site.page.href")
                try Expect.throwsError("site.tree.orphan") {
                    _ = try FixtureOrphan.pageTree()
                }
            }

            Step(
                "links resolve within a site and across sites"
            ) {
                let directory = Site.Directory([FixtureHome.self, FixtureDocs.self])

                try Expect.equal(
                    try directory.href(for: FixtureHome.Offer.consult, from: FixtureHome.host),
                    "/offer/consult/",
                    "site.link.same-site"
                )
                try Expect.equal(
                    try directory.href(for: FixtureDocs.basics, from: FixtureHome.host),
                    "https://docs.fixture.example/basics/",
                    "site.link.cross-site"
                )
                try Expect.equal(
                    directory.page(FixtureDocs.basics.pageKey)?.summary,
                    "Start here",
                    "site.link.hover-card-metadata"
                )

                let prose = StructuredContent.prose(
                    "Book a \(link: "consult", to: FixtureHome.Offer.consult) or read \(link: "the basics", to: FixtureDocs.basics)."
                )
                let resolver = directory.resolver(from: FixtureHome.host)

                guard case .paragraph(let inlines) = prose,
                      case .link(let first, _) = inlines[1],
                      case .link(let second, _) = inlines[3]
                else {
                    throw TestFlowAssertionFailure(label: "site.link.prose", message: "expected two links")
                }

                try Expect.equal(resolver.url(first), "/offer/consult/", "site.link.prose.same-site")
                try Expect.equal(resolver.url(second), "https://docs.fixture.example/basics/", "site.link.prose.cross-site")
            }

            Step(
                "a declared site builds into an artifact tree"
            ) {
                let tree = try FixtureHome.artifactTree { page, _ in
                    PageRenderOutput(
                        document: HTMLDocument(
                            attributes: .empty,
                            head: [],
                            body: [HTML.text(page.title)]
                        )
                    )
                }

                try Expect.equal(
                    tree.entries.map { $0.path.rendered(asRootPath: false) },
                    ["index.html", "offer/index.html", "offer/consult/index.html"],
                    "site.tree.artifacts"
                )
            }

            Step(
                "file pages keep their .html URLs and files"
            ) {
                try Expect.equal(FixtureFiles.contact.href, "/contact.html", "site.file.href")
                try Expect.equal(FixtureFiles.reactivity.href, "/offer/reactivity.html", "site.file.nested-href")
                try Expect.equal(FixtureFiles.contact.identifier.rawValue, "contact", "site.file.identifier")
                try Expect.equal(FixtureFiles.reactivity.identifier.rawValue, "offer.reactivity", "site.file.nested-identifier")
                try Expect.equal(FixtureFiles.offer.href, "/offer/", "site.file.directory-kept")

                let tree = try FixtureFiles.artifactTree { page, _ in
                    PageRenderOutput(
                        document: HTMLDocument(
                            attributes: .empty,
                            head: [],
                            body: [HTML.text(page.title)]
                        )
                    )
                }

                try Expect.equal(
                    tree.entries.map { $0.path.rendered(asRootPath: false) },
                    ["index.html", "contact.html", "offer/index.html", "offer/reactivity.html"],
                    "site.file.artifacts"
                )
            }

            Step(
                "an internal page exists in builds with internal content, presets or not"
            ) {
                func paths(_ environment: BuildEnvironment) throws -> [String] {
                    try FixtureFiles.artifactTree(in: environment) { page, _ in
                        PageRenderOutput(
                            document: HTMLDocument(attributes: .empty, head: [], body: [HTML.text(page.title)])
                        )
                    }
                    .entries.map { $0.path.rendered(asRootPath: false) }
                }

                let preview = BuildEnvironment(identifier: "preview", traits: [.internal_content])

                try Expect.true(!(try paths(.public)).contains("draft/index.html"), "site.audience.public")
                try Expect.true(try paths(.test).contains("draft/index.html"), "site.audience.test")
                try Expect.true(try paths(preview).contains("draft/index.html"), "site.audience.custom-build")
            }

            Step(
                "a page that contributes no styles doesn't link the site sheet"
            ) {
                let tree = try FixtureFiles.artifactTree(in: .test) { page, _ in
                    PageRenderOutput(
                        document: HTMLDocument(attributes: .empty, head: [], body: [HTML.text(page.title)])
                    )
                }
                guard let draft = tree.entries.first(where: { $0.path.rendered(asRootPath: false) == "draft/index.html" }) else {
                    throw SiteDeclarationFlowFailure.missing("draft/index.html")
                }
                let html = String(decoding: try tree.bytes(for: draft.key), as: UTF8.self)
                try Expect.true(!html.contains("site.css"), "site.unstyled-page")
            }

            Step(
                "a built page keeps its body as text: same bytes, its elements made again on request"
            ) {
                var tree = try FixtureFiles.artifactTree(in: .test) { page, _ in
                    PageRenderOutput(
                        document: HTMLDocument(
                            attributes: .empty,
                            head: [],
                            body: [
                                HTML.main { HTML.h1 { HTML.text(page.title) }; HTML.pre { HTML.text("a\n  b") } },
                                HTML.p { HTML.text("after") },
                            ]
                        )
                    )
                }
                func document(_ tree: ArtifactTree) throws -> (ArtifactKey, HTMLDocument) {
                    guard let entry = tree.entries.first, case .document(let document) = entry.artifact else {
                        throw SiteDeclarationFlowFailure.missing("index.html")
                    }
                    return (entry.key, document)
                }

                let (key, sealed) = try document(tree)
                let full = try sealed.unsealed()
                try Expect.true(!sealed.body.contains { $0 is HTMLElement }, "site.sealed.no-elements")
                try Expect.equal(full.body.compactMap { ($0 as? HTMLElement)?.tag.name }, ["main", "p"], "site.sealed.elements")

                let expected = full.render(options: tree.render.html)
                try Expect.equal(String(decoding: try tree.bytes(for: key), as: UTF8.self), expected, "site.sealed.bytes")
                // another style than the kept text's
                try Expect.equal(
                    sealed.render(options: .init(pretty: !tree.render.html.indentation)),
                    full.render(options: .init(pretty: !tree.render.html.indentation)),
                    "site.sealed.other-options"
                )

                try tree.addressAssetsByContent()
                try Expect.equal(String(decoding: try tree.bytes(for: key), as: UTF8.self), expected, "site.sealed.bytes-after-addressing")
                // the text is let go by now; the document still renders
                try Expect.equal(try document(tree).1.render(options: tree.render.html), expected, "site.sealed.released")
            }

            Step(
                "sitemap, robots and llms.txt derive from the declaration and the build"
            ) {
                func build(_ environment: BuildEnvironment) throws -> (ArtifactTree, (String) throws -> String?) {
                    let tree = try FixtureDerived.artifactTree(
                        in: environment,
                        materialization: .init(paths: .standard, head: Site.Head(siteName: "Derived", language: "en")),
                        derived: .standard()
                    ) { page, _ in
                        PageRenderOutput(document: HTMLDocument(attributes: .empty, head: [], body: [HTML.text(page.title)]))
                    }
                    func text(_ path: String) throws -> String? {
                        guard let entry = tree.entries.first(where: { $0.path.rendered(asRootPath: false) == path }) else { return nil }
                        return String(decoding: try tree.bytes(for: entry.key), as: UTF8.self)
                    }
                    return (tree, text)
                }

                let (liveTree, live) = try build(.public)
                try Expect.true(
                    !liveTree.entries.contains { $0.path.rendered(asRootPath: false) == "assets/css/site.css" },
                    "derived.no-empty-site-sheet"
                )
                let sitemap = try Expect.notNil(try live("sitemap.xml"), "derived.sitemap.public")
                try Expect.true(sitemap.contains("<loc>https://derived.example/about.html</loc>"), "derived.sitemap.file-page")
                try Expect.true(sitemap.contains("<loc>https://derived.example/offer/consult/</loc>"), "derived.sitemap.nested")
                try Expect.true(!sitemap.contains("mail.html"), "derived.sitemap.unlisted")
                try Expect.true(!sitemap.contains("draft"), "derived.sitemap.internal")
                try Expect.equal(
                    try live("robots.txt"),
                    "User-agent: *\nAllow: /\n\nSitemap: https://derived.example/sitemap.xml\n",
                    "derived.robots.public"
                )

                let llms = try Expect.notNil(try live("llms.txt"), "derived.llms")
                try Expect.equal(
                    llms,
                    """
                    # Derived

                    > A site with derived files

                    ## Pages

                    - [About](https://derived.example/about.html): Who we are

                    ## Offer

                    - [Offer](https://derived.example/offer/): What we offer
                    - [Consult & more](https://derived.example/offer/consult/)

                    """,
                    "derived.llms.layout"
                )

                let mailPage = try Expect.notNil(try live("mail.html"), "derived.unlisted-exists")
                try Expect.true(mailPage.contains("noindex"), "derived.unlisted-noindex")
                try Expect.true(!(try live("about.html") ?? "").contains("noindex"), "derived.listed-indexed")

                let (_, test) = try build(.test)
                try Expect.true(try test("sitemap.xml") == nil, "derived.sitemap.test-none")
                try Expect.equal(try test("robots.txt"), "User-agent: *\nDisallow: /\n", "derived.robots.test")
                try Expect.true((try test("about.html") ?? "").contains("noindex"), "derived.test-noindex")
                try Expect.true((try test("llms.txt") ?? "").contains("[Draft]"), "derived.llms.follows-audience")
            }

            Step(
                "the Markdown projection: {page}.md for listed pages, head links, llms.txt to the Markdown, llms-full.txt"
            ) {
                let projection = Site.MarkdownProjection(directory: Site.Directory([FixtureDerived.self])) { _, page, _ in
                    var blocks: [StructuredContent] = [.heading(level: 1, anchor: nil, content: [.text(page.title)])]
                    if let summary = page.summary {
                        blocks.append(.paragraph([
                            .text(summary + ", see "),
                            .link(target: .page(FixtureDerived.offer.pageKey, anchor: nil), content: [.text("Offer")]),
                            .text("."),
                        ]))
                    }
                    return .collection(blocks)
                }
                let tree = try FixtureDerived.artifactTree(
                    in: .public,
                    materialization: .init(paths: .standard, head: Site.Head(siteName: "Derived", language: "en")),
                    derived: .standard(markdown: projection)
                ) { page, _ in
                    PageRenderOutput(document: HTMLDocument(attributes: .empty, head: [], body: [HTML.text(page.title)]))
                }
                func text(_ path: String) throws -> String? {
                    guard let entry = tree.entries.first(where: { $0.path.rendered(asRootPath: false) == path }) else { return nil }
                    return String(decoding: try tree.bytes(for: entry.key), as: UTF8.self)
                }

                try Expect.equal(
                    tree.entries.map { $0.path.rendered(asRootPath: false) }.filter { $0.hasSuffix(".md") },
                    ["index.html.md", "about.html.md", "offer/index.html.md", "offer/consult/index.html.md"],
                    "markdown.paths"
                )
                try Expect.equal(try text("about.html.md"), "# About\n\nWho we are, see [Offer](/offer/).\n", "markdown.page")
                try Expect.true(
                    (try text("about.html") ?? "").contains(#"<link rel="alternate" type="text/markdown" href="/about.html.md">"#),
                    "markdown.head-link"
                )
                try Expect.true(!(try text("mail.html") ?? "").contains("text/markdown"), "markdown.unlisted-no-link")
                try Expect.true(
                    (try text("llms.txt") ?? "").contains("- [About](https://derived.example/about.html.md): Who we are"),
                    "markdown.llms-links"
                )
                let full = try Expect.notNil(try text("llms-full.txt"), "markdown.llms-full")
                try Expect.true(full.hasPrefix("# Derived\n\n> A site with derived files\n\n* * *\n\nSource: https://derived.example/\n"), "markdown.llms-full.head")
                try Expect.true(
                    full.contains("Source: https://derived.example/about.html\n\n# About\n\nWho we are, see [Offer](https://derived.example/offer/)."),
                    "markdown.llms-full.absolute"
                )
                try Expect.equal(
                    FixtureDerived.diagnose(tree, in: .public).filter { $0.rule == .emptyMarkdown }.map(\.page),
                    ["/offer/consult/"],
                    "markdown.empty-diagnostic"
                )

                let split = try FixtureDerived.artifactTree(
                    in: .public,
                    materialization: .init(paths: .standard, head: Site.Head(siteName: "Derived", language: "en")),
                    derived: .standard(llms: .init(full: false, scope: .sections), markdown: projection)
                ) { page, _ in
                    PageRenderOutput(document: HTMLDocument(attributes: .empty, head: [], body: [HTML.text(page.title)]))
                }
                let paths = split.entries.map { $0.path.rendered(asRootPath: false) }
                try Expect.true(paths.contains("about.html.md") && !paths.contains("llms-full.txt"), "markdown.llms-full.off")
                let index = try Expect.notNil(split.entries.first { $0.path.rendered(asRootPath: false) == "llms.txt" }, "markdown.llms-sections")
                try Expect.equal(
                    String(decoding: try split.bytes(for: index.key), as: UTF8.self),
                    """
                    # Derived

                    > A site with derived files

                    Only the sections are listed here. \(paths.filter { $0.hasSuffix(".md") }.count) pages are also Markdown: add `.md` to an address that ends in a file name (`https://derived.example/about.html` → `https://derived.example/about.html.md`); add `index.html.md` to an address that ends in `/` (`https://derived.example/offer/` → `https://derived.example/offer/index.html.md`).

                    ## Pages

                    - [About](https://derived.example/about.html.md): Who we are
                    - [Offer](https://derived.example/offer/index.html.md): What we offer

                    """,
                    "markdown.llms-sections.text"
                )
            }

            Step(
                "a site unlisted as a whole: every page noindex, nothing in the sitemap, llms.txt, the Markdown or the menu"
            ) {
                let projection = Site.MarkdownProjection(directory: Site.Directory([FixtureClosed.self])) { _, page, _ in
                    .paragraph([.text(page.title)])
                }
                let tree = try FixtureClosed.artifactTree(
                    in: .public,
                    materialization: .init(paths: .standard, head: Site.Head(siteName: "Closed", language: "en")),
                    derived: .standard(markdown: projection)
                ) { page, _ in
                    PageRenderOutput(document: HTMLDocument(attributes: .empty, head: [], body: [HTML.text(page.title)]))
                }
                func text(_ path: String) throws -> String {
                    let entry = try Expect.notNil(tree.entries.first { $0.path.rendered(asRootPath: false) == path }, "closed.\(path)")
                    return String(decoding: try tree.bytes(for: entry.key), as: UTF8.self)
                }

                let paths = tree.entries.map { $0.path.rendered(asRootPath: false) }
                try Expect.equal(paths.filter { $0.hasSuffix(".md") || $0 == "llms-full.txt" }, [], "closed.no-markdown")
                try Expect.true(!(try text("sitemap.xml")).contains("<loc>"), "closed.sitemap-empty")
                try Expect.true(!(try text("llms.txt")).contains("closed.example"), "closed.llms-no-pages")
                for path in ["index.html", "account/index.html"] {
                    let html = try text(path)
                    try Expect.true(html.contains("noindex"), "closed.noindex.\(path)")
                    try Expect.true(!html.contains("text/markdown"), "closed.no-link.\(path)")
                }
                try Expect.equal(
                    FixtureClosed.navigationTree(in: .public).trail(to: FixtureClosed.account),
                    [],
                    "closed.not-in-menu"
                )
            }

            Step(
                "a linked page: noindex and out of the sitemap and llms.txt, its Markdown kept"
            ) {
                let projection = Site.MarkdownProjection(directory: Site.Directory([FixtureLinked.self])) { _, page, _ in
                    .paragraph([.text(page.title)])
                }
                let tree = try FixtureLinked.artifactTree(
                    in: .public,
                    materialization: .init(paths: .standard, head: Site.Head(siteName: "Linked", language: "en")),
                    derived: .standard(markdown: projection)
                ) { page, _ in
                    PageRenderOutput(document: HTMLDocument(attributes: .empty, head: [], body: [HTML.text(page.title)]))
                }
                func text(_ path: String) throws -> String {
                    let entry = try Expect.notNil(tree.entries.first { $0.path.rendered(asRootPath: false) == path }, "linked.\(path)")
                    return String(decoding: try tree.bytes(for: entry.key), as: UTF8.self)
                }

                try Expect.equal(
                    tree.entries.map { $0.path.rendered(asRootPath: false) }.filter { $0.hasSuffix(".md") },
                    ["index.html.md", "note/index.html.md"],
                    "linked.markdown"
                )
                let note = try text("note/index.html")
                try Expect.true(note.contains("noindex"), "linked.noindex")
                try Expect.true(note.contains(#"type="text/markdown" href="/note/index.html.md""#), "linked.head-link")
                for file in ["sitemap.xml", "llms.txt", "llms-full.txt"] {
                    try Expect.true(!(try text(file)).contains("/note/"), "linked.not-in.\(file)")
                }
                try Expect.equal(FixtureLinked.pages.map(FixtureLinked.effectiveListing), [.listed, .linked, .unlisted], "linked.effective")
                try Expect.equal(FixtureClosed.effectiveListing(of: FixtureLinked.note), .unlisted, "linked.site-wins")
            }

            Step(
                "an empty title fails the declaration"
            ) {
                do {
                    _ = try FixtureEmptyTitle.pageTree()
                    try Expect.true(false, "site.empty-title-fails")
                } catch let error as Site.DeclarationError {
                    try Expect.true(error == .emptyTitle(host: "empty.example", path: "/blank/"), "site.empty-title-error")
                }
            }

            Step(
                "head tags a page wrote itself are kept, not repeated"
            ) {
                let head = Site.Head(
                    siteName: "Fixture",
                    description: "The site.",
                    language: "en"
                )
                func build(writingCanonical: Bool) throws -> ArtifactTree {
                    try FixtureFiles.artifactTree(
                        in: .test,
                        materialization: .init(paths: .standard, head: head)
                    ) { page, _ in
                        PageRenderOutput(
                            document: HTMLDocument(
                                attributes: HTMLDocumentAttributes(html: ["lang": "nl"]),
                                head: [HTML.meta(["name": "description", "content": "The page."])]
                                    + (writingCanonical
                                        ? [HTMLElement(.link, attrs: ["rel": "canonical", "href": "https://files.example/own"], children: [])]
                                        : []),
                                body: [HTML.text(page.title)]
                            )
                        )
                    }
                }

                do {
                    _ = try build(writingCanonical: true)
                    try Expect.true(false, "site.head.written-canonical-fails")
                } catch let error as StaticDocumentHeadIntegrationError {
                    try Expect.true(error == .writtenCanonical("/"), "site.head.written-canonical-error")
                }

                do {
                    _ = try FixtureFiles.artifactTree(in: .test, materialization: .init(paths: .standard, head: head)) { page, _ in
                        PageRenderOutput(
                            document: HTMLDocument(attributes: .empty, head: [HTML.meta(["name": "robots", "content": "index, follow"])], body: [HTML.text(page.title)])
                        )
                    }
                    try Expect.true(false, "site.head.written-robots-fails")
                } catch let error as StaticDocumentHeadIntegrationError {
                    try Expect.true(error == .writtenRobots("/"), "site.head.written-robots-error")
                }

                let tree = try build(writingCanonical: false)
                guard let draft = tree.entries.first(where: { $0.path.rendered(asRootPath: false) == "draft/index.html" }) else {
                    throw SiteDeclarationFlowFailure.missing("draft/index.html")
                }
                let html = String(decoding: try tree.bytes(for: draft.key), as: UTF8.self)
                try Expect.equal(html.components(separatedBy: "name=\"description\"").count - 1, 1, "site.head.description-once")
                try Expect.true(html.contains("The page.") && !html.contains("The site."), "site.head.page-description-kept")
                try Expect.equal(html.components(separatedBy: "rel=\"canonical\"").count - 1, 1, "site.head.canonical-once")
                try Expect.true(html.contains("href=\"https://files.example/draft/\""), "site.head.canonical-from-declaration")
                try Expect.true(html.contains("lang=\"en\""), "site.head.lang")
                try Expect.equal(html.components(separatedBy: "lang=").count - 1, 1, "site.head.lang-once")
                try Expect.true(html.contains("name=\"text-scale\" content=\"scale\""), "site.head.text-scale")
                try Expect.true(html.contains("og:title"), "site.head.other-tags-added")
            }
        }
}

private enum SiteDeclarationFlowFailure: Error {
    case missing(String)
}
