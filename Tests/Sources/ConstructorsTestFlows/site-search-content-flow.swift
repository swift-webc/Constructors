@_spi(Testing) import Constructors
import Foundation
import HTML
import Primitives
import TestFlows

/// A site with an article that breaks the search content checks and one that
/// follows them.
private enum FixtureSearchContent: Site.Declaring {
    static let host = "search.example"

    static let home = Site.Page(FixtureSearchContent.self, path: [], title: "Home", summary: "Home")
    static let careless = Site.Page(FixtureSearchContent.self, path: ["careless"], title: "Careless", summary: "Schrijf hier. [Voeg een samenvatting toe]")
    static let careful = Site.Page(FixtureSearchContent.self, path: ["careful"], title: "Careful", summary: "A careful article")
    static let draft = Site.Page(FixtureSearchContent.self, path: ["draft"], title: "Draft", summary: "Not listed", listing: .unlisted)

    static var pages: [Site.Page] {
        [home, careless, careful, draft]
    }

    static func data(_ page: Site.Page) -> [String] {
        switch page.path {
        case ["careless"]:
            return [#"{"@context":"https://schema.org","@type":"TechArticle","headline":"X","image":"https://search.example/images/gone.jpg","datePublished":"2026-05-02","dateModified":"2026-05-01","author":[{"@type":"Person","name":"ChatGPT"},{"@type":"Person","name":"Anna de Vries"}]}"#]
        case ["careful"]:
            return [#"{"@context":"https://schema.org","@type":"Article","headline":"X","image":"https://elsewhere.example/a.jpg","datePublished":"2026-05-01","dateModified":"2026-05-02T09:00:00+02:00","author":{"@type":"Person","name":"Claude Dupont","url":"https://search.example/about/"}}"#]
        default:
            return []
        }
    }

    static func body(_ page: Site.Page) -> [any HTMLNode] {
        switch page.path {
        case ["careless"]:
            return [
                HTML.main(["data-nosnippet": ""]) {
                    HTML.h1 { HTML.text("Careless") }
                    HTML.p { HTML.text("As an AI language model, I think dogs are nice.") }
                    HTML.a("https://example.com/?utm_source=chatgpt.com") { HTML.text("Source") }
                    HTML.img(src: "https://elsewhere.example/IMG_2041.jpg", alt: "A dog")
                },
            ]
        case ["careful"]:
            return [
                HTML.main {
                    HTML.h1 { HTML.text("Careful") }
                    HTML.el(.time, ["datetime": "2026-05-01"]) { HTML.text("1 mei 2026") }
                    HTML.el(.pre) { HTML.el(.code) { HTML.span { HTML.text("lorem ipsum") } } }
                    HTML.img(src: "https://elsewhere.example/hond-aan-de-lijn.jpg", alt: "A dog on a leash")
                },
            ]
        case ["draft"]:
            return [HTML.main { HTML.h1 { HTML.text("Lorem ipsum") } }]
        default:
            return [HTML.main { HTML.h1 { HTML.text("Home") } }]
        }
    }

    static func tree(
        in environment: BuildEnvironment
    ) throws -> ArtifactTree {
        try artifactTree(
            in: environment,
            materialization: .init(paths: .standard, head: Site.Head(siteName: "Search", language: "nl"))
        ) { page, _ in
            PageRenderOutput(
                document: HTMLDocument(attributes: .empty, head: [], body: body(page)),
                head: DocumentHead(description: page.summary, structuredData: data(page))
            )
        }
    }
}

extension ConstructorsFlowSuite {
    static let siteSearchContent =
        TestFlow(
            "site-search-content",
            title: "The search content checks find leftovers, wrong authors and dates, unserved images and blocked snippets, and only warn or advise",
            tags: ["constructors", "site", "diagnostics", "search"]
        ) {
            Step(
                "an article that breaks them gets every finding; one that follows them gets none"
            ) {
                let evaluation = FixtureSearchContent.evaluate(try FixtureSearchContent.tree(in: .public), in: .public)
                func messages(_ rule: Site.DiagnosticRule, _ page: String) -> [String] {
                    evaluation.findings.filter { $0.rule == rule && $0.page == page }.map(\.message)
                }

                for rule in Site.DiagnosticRule.searchContent {
                    try Expect.true(!messages(rule, "/careless/").isEmpty, "careless.\(rule.rawValue)")
                    try Expect.equal(messages(rule, "/careful/"), [], "careful.\(rule.rawValue)")
                    try Expect.true(evaluation.checks.contains { $0.rule == rule && $0.pages.contains("/careful/") }, "careful.ran.\(rule.rawValue)")
                }

                let residue = messages(.aiResidue, "/careless/").joined()
                try Expect.true(residue.contains("as an ai language model"), "residue.text")
                try Expect.true(residue.contains("[voeg"), "residue.description")
                try Expect.true(residue.contains("utm_source=chatgpt.com"), "residue.link")
                try Expect.equal(messages(.schemaAuthorLink, "/careless/").count, 2, "author.unlinked")
                try Expect.true(messages(.metaImage, "/careless/").first?.contains("/images/gone.jpg") == true, "image.names-it")
            }

            Step(
                "a page that isn't listed is checked too; only its snippet is its own business"
            ) {
                let evaluation = FixtureSearchContent.evaluate(try FixtureSearchContent.tree(in: .public), in: .public)
                try Expect.true(evaluation.findings.contains { $0.rule == .aiResidue && $0.page == "/draft/" }, "draft.residue")
                try Expect.true(evaluation.checks.first { $0.rule == .snippetAllowed }?.pages.contains("/draft/") == false, "draft.snippet-not-applicable")
                let test = FixtureSearchContent.evaluate(try FixtureSearchContent.tree(in: .test), in: .test)
                try Expect.true(!test.checks.contains { $0.rule == .snippetAllowed }, "unindexed.snippet-not-applicable")
            }

            Step(
                "author and date forms"
            ) {
                func problems(_ members: String) -> [String] {
                    FixtureSearchContent.articleProblems(jsonLD: #"{"@type":"BlogPosting","# + members + "}")
                }
                try Expect.equal(problems(#""author":{"@type":"Organization","name":"Smith & Zonen"},"datePublished":"2026-05-01T10:00:00Z""#), [], "forms.organization-ampersand")
                try Expect.equal(problems(#""author":{"@id":"https://search.example/#anna"}"#), [], "forms.reference")
                try Expect.equal(problems(#""author":"Anna""#).count, 1, "forms.plain-text")
                try Expect.equal(problems(#""author":{"@type":"Person","name":"Anna en Bram"}"#).count, 1, "forms.merged")
                try Expect.equal(problems(#""author":{"@type":"Person","name":"Door Anna"}"#).count, 1, "forms.prefix")
                try Expect.equal(problems(#""author":{"@type":"Thing","name":"Anna"}"#).count, 1, "forms.thing")
                try Expect.equal(problems(#""datePublished":"2026-05-01T10:00:00""#).count, 1, "forms.no-timezone")
                try Expect.equal(problems(#""datePublished":"1 mei 2026""#).count, 1, "forms.not-iso")
                try Expect.equal(problems(#""datePublished":"2026-13-01""#).count, 1, "forms.no-such-month")
            }

            Step(
                "they never error, are catalogued, and a site can change the list"
            ) {
                let tree = try FixtureSearchContent.tree(in: .public)
                let findings = FixtureSearchContent.diagnose(tree, in: .public)
                let own = findings.filter { Site.DiagnosticRule.searchContent.contains($0.rule) }
                try Expect.true(!own.contains { $0.severity == .error }, "search.never-error")
                try Expect.true(own.contains { $0.rule == .aiResidue && $0.severity == .warning }, "search.warning")
                try Expect.true(own.contains { $0.rule == .schemaAuthorLink && $0.severity == .notice }, "search.notice")
                try Expect.true(Site.DiagnosticRule.searchContent.allSatisfy { $0.explanation != $0.rawValue && Site.DiagnosticRule.catalog.contains($0) }, "search.catalogued")

                let off = Site.Diagnostics(thresholds: .init(residue: []))
                try Expect.true(!FixtureSearchContent.diagnose(tree, in: .public, settings: off).contains { $0.rule == .aiResidue }, "search.list-per-site")
            }
        }
}
