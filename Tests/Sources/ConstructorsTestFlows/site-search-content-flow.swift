@_spi(Testing) import Constructors
import Foundation
import HTML
import Primitives
import TestFlows

/// A site with revisions: two live on their own, a live and a pending release.
private enum FixtureRevised: Site.Declaring {
    static let host = "revised.example"

    static let home = Site.Page(FixtureRevised.self, path: [], title: "Home", published: "2022")
    static let offer = Site.Page(FixtureRevised.self, path: ["offer"], title: "Offer")
    static let next = Site.Page(FixtureRevised.self, path: ["next"], title: "Next")

    static var pages: [Site.Page] { [home, offer, next] }

    static let revisions = Site.Revisions(
        [
            .init([.topic(offer, "prices"), .page(home)], .revised, "Prices", started: "2026-06-01", published: "2026-06-10", notice: .public),
            .init(offer, .expanded, "Packages", published: "2026-05-20"),
        ],
        releases: [
            .init("launch", title: "Launch", published: "2026-05-01", [
                .init(offer, .expanded, "The offer", started: "2026-04-01", notice: .public),
            ]),
            .init("next", title: "Next", published: nil, [
                .init([.page(next), .page(offer)], .expanded, "A next page", started: "2026-07-01", notice: .public),
            ]),
        ]
    )
}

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
        in environment: BuildEnvironment,
        dated day: Site.Profile.Day? = nil
    ) throws -> ArtifactTree {
        var derived = Site.Derivations.none
        if let day {
            derived.sitemap = true
            derived.dates = { _ in .init(modified: day) }
        }
        return try artifactTree(
            in: environment,
            materialization: .init(paths: .standard, head: Site.Head(siteName: "Search", language: "nl")),
            derived: derived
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
                "the sitemap gives declared dates, and only a wrong or missing one is a finding"
            ) {
                let page = Site.Page(FixtureSearchContent.self, path: ["careful"], title: "Careful", published: "2026-05-01", modified: "2026-05-02")
                try Expect.equal(page.dates.last, "2026-05-02", "dates.last")
                let sitemap = Site.DerivedText.sitemap([
                    (url: "https://search.example/careful/", modified: page.dates.last),
                    (url: "https://search.example/month/", modified: "2026-05"),
                    (url: "https://search.example/undated/", modified: nil),
                ])
                try Expect.true(sitemap.contains("<lastmod>2026-05-02</lastmod>"), "dates.lastmod")
                try Expect.equal(sitemap.components(separatedBy: "<lastmod>").count, 2, "dates.only-whole-days")

                func problems(_ sitemap: String, _ marked: [String: String]) -> Int {
                    FixtureSearchContent.sitemapDateProblems(sitemap, marked: marked).count
                }
                try Expect.equal(problems(sitemap, ["https://search.example/careful/": "2026-05-02"]), 0, "dates.agree")
                try Expect.equal(problems(sitemap, ["https://search.example/careful/": "2026-05-03"]), 1, "dates.differ")
                try Expect.equal(problems(sitemap, ["https://search.example/undated/": "2026-05-03"]), 1, "dates.missing")
                func form(_ value: String) -> Int {
                    problems("<url><loc>https://search.example/</loc><lastmod>\(value)</lastmod></url>", [:])
                }
                try Expect.equal(form("2026-05-02T09:00:00+02:00"), 0, "dates.time-with-zone")
                try Expect.equal(form("2026-05-02T09:00:00"), 1, "dates.time-without-zone")
                try Expect.equal(form("2 mei 2026"), 1, "dates.not-iso")

                // a site's own source of dates reaches the built sitemap and
                // is held against the page's markup
                func findings(_ day: Site.Profile.Day) throws -> [String] {
                    let tree = try FixtureSearchContent.tree(in: .public, dated: day)
                    return FixtureSearchContent.evaluate(tree, in: .public).findings.filter { $0.rule == .sitemapDates }.map(\.message)
                }
                try Expect.equal(try findings("2026-05-02").filter { $0.contains("/careful/") }, [], "dates.site-agrees")
                try Expect.equal(try findings("2026-05-09").filter { $0.contains("/careful/") }.count, 1, "dates.site-differs")
            }

            Step(
                "revisions date the pages once live; only public, live ones may be shown"
            ) {
                let revisions = FixtureRevised.revisions
                try Expect.equal(revisions.history(of: FixtureRevised.offer).map(\.revision.text), ["The offer", "Packages", "Prices", "A next page"], "revisions.order")
                try Expect.equal(revisions.history(of: FixtureRevised.offer).map(\.kind), [.published, .expanded, .revised, .expanded], "revisions.first-is-publication")
                try Expect.equal(revisions.notices(of: FixtureRevised.offer).map(\.revision.text), ["The offer", "Prices"], "revisions.no-internal-or-pending")
                try Expect.equal(revisions.entries[2].topics(on: FixtureRevised.offer), ["prices"], "revisions.topics")

                try Expect.equal(FixtureRevised.dates(of: FixtureRevised.offer), .init(published: "2026-05-01", modified: "2026-06-10"), "revisions.dates")
                try Expect.equal(FixtureRevised.dates(of: FixtureRevised.home), .init(published: "2022", modified: "2026-06-10"), "revisions.declared-publication")
                try Expect.equal(FixtureRevised.dates(of: FixtureRevised.next).last, nil, "revisions.pending-undated")

                let tree = try FixtureRevised.artifactTree(in: .public, derived: .standard()) { page, _ in
                    PageRenderOutput(document: HTMLDocument(attributes: .empty, head: [], body: [HTML.main { HTML.h1 { HTML.text(page.title) } }]))
                }
                let entry = try Expect.notNil(tree.entries.first { $0.path.rendered(asRootPath: false) == "sitemap.xml" }, "revisions.sitemap")
                let sitemap = String(decoding: try tree.bytes(for: entry.key), as: UTF8.self)
                try Expect.equal(sitemap.components(separatedBy: "<lastmod>2026-06-10</lastmod>").count, 3, "revisions.lastmod")
                try Expect.true(sitemap.contains("<loc>https://revised.example/next/</loc>\n    </url>"), "revisions.no-lastmod-pending")

                let findings = FixtureRevised.evaluate(tree, in: .public).findings
                try Expect.equal(findings.filter { $0.rule == .revisionsValid }.count, 0, "revisions.valid")
                let pending = findings.filter { $0.rule == .revisionsPending }
                try Expect.equal(pending.map(\.severity), [.notice], "revisions.pending-notice")

                let site = Site.Revisions([
                    .init([.site], .revised, "Shown", published: "2026-06-01", notice: .public),
                    .init([.site], .revised, "Internal", published: "2026-06-01"),
                    .init([.site], .revised, "Pending", notice: .public),
                ])
                try Expect.equal(site.siteNotices.map(\.revision.text), ["Shown"], "revisions.site-notices")

                let wrong = Site.Revisions([
                    .init(FixtureRevised.offer, .revised, "Backwards", started: "2026-06-02", published: "2026-06-01"),
                    .init(FixtureSearchContent.careful, .revised, "Elsewhere", published: "2026-06-01"),
                ])
                try Expect.equal(wrong.problems(pages: FixtureRevised.pages).count, 2, "revisions.problems")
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
