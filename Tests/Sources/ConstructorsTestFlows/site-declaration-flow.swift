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
                    ["index.html", "offer/index.html", "offer/consult/index.html", "assets/css/site.css"],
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
                    ["index.html", "contact.html", "offer/index.html", "offer/reactivity.html", "assets/css/site.css"],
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
                "head tags a page wrote itself are kept, not repeated"
            ) {
                let head = Site.Head(
                    siteName: "Fixture",
                    description: "The site.",
                    canonicalBase: URL(string: "https://example.com/")
                )
                let tree = try FixtureFiles.artifactTree(
                    in: .test,
                    materialization: .init(paths: .standard, head: head)
                ) { page, _ in
                    PageRenderOutput(
                        document: HTMLDocument(
                            attributes: .empty,
                            head: [
                                HTML.meta(["name": "description", "content": "The page."]),
                                HTMLElement("link", attrs: ["rel": "canonical", "href": "https://example.com/own"], children: []),
                            ],
                            body: [HTML.text(page.title)]
                        )
                    )
                }
                guard let draft = tree.entries.first(where: { $0.path.rendered(asRootPath: false) == "draft/index.html" }) else {
                    throw SiteDeclarationFlowFailure.missing("draft/index.html")
                }
                let html = String(decoding: try tree.bytes(for: draft.key), as: UTF8.self)
                try Expect.equal(html.components(separatedBy: "name=\"description\"").count - 1, 1, "site.head.description-once")
                try Expect.true(html.contains("The page.") && !html.contains("The site."), "site.head.page-description-kept")
                try Expect.equal(html.components(separatedBy: "rel=\"canonical\"").count - 1, 1, "site.head.canonical-once")
                try Expect.true(html.contains("og:title"), "site.head.other-tags-added")
            }
        }
}

private enum SiteDeclarationFlowFailure: Error {
    case missing(String)
}
