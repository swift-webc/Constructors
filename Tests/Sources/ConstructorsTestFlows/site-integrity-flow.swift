@_spi(Testing) import Constructors
import Foundation
import HTML
import Primitives
import TestFlows

/// A site with a page that breaks the integrity checks and one that passes
/// them.
private enum FixtureIntegrity: Site.Declaring {
    static let host = "integrity.example"

    static let home = Site.Page(FixtureIntegrity.self, path: [], title: "Home", summary: "Home")
    static let broken = Site.Page(FixtureIntegrity.self, path: ["broken"], title: "Broken", summary: "Broken")
    static let sound = Site.Page(FixtureIntegrity.self, path: ["sound"], title: "Sound", summary: "Sound", terms: ["sound"])

    static var pages: [Site.Page] { [home, broken, sound] }

    static let settings = Site.Diagnostics(thresholds: .init(paidLinks: ["/naar/lead"]))

    static func data(_ page: Site.Page) -> [String] {
        switch page.path {
        case []:
            return [#"{"@context":"https://schema.org","@graph":[{"@type":"Organization","@id":"https://integrity.example/#organization","name":"Integrity","telephone":"06 1"},{"@type":"WebSite","@id":"https://integrity.example/#website","name":"Integrity","url":"https://integrity.example/","publisher":{"@id":"https://integrity.example/#organization"}}]}"#]
        case ["broken"]:
            return [#"{"@context":"https://schema.org","@type":"LocalBusiness","@id":"https://integrity.example/#organization","name":"Integrity","telephone":"06 2","founder":{"@id":"https://integrity.example/#nobody"},"memberOf":{"@id":"https://elsewhere.example/#club"}}"#]
        default:
            return []
        }
    }

    static func body(_ page: Site.Page, internalLink: Bool) -> [any HTMLNode] {
        switch page.path {
        case ["broken"]:
            return [
                HTML.main {
                    HTML.h1(["id": "top"]) { HTML.text("Broken") }
                    HTML.p(["id": "top"]) { HTML.text("Some **bold** text for {{name}}") }
                    HTML.p { HTML.text("undefined") }
                    HTML.div(["aria-labelledby": "nowhere"]) { HTML.text("A panel") }
                    HTML.a("/naar/lead") { HTML.text("Lead") }
                    HTML.a("https://partner.bol.com/click?id=1") { HTML.text("Bol") }
                    HTML.a("http://elsewhere.example/") { HTML.text("Elsewhere") }
                    HTML.a("/sound/") { HTML.text("Sound") }
                    if internalLink {
                        HTML.a("https://staging.integrity.lan/") { HTML.text("Staging") }
                    }
                },
            ]
        case ["sound"]:
            return [
                HTML.main {
                    HTML.h1(["id": "sound"]) { HTML.text("Sound") }
                    HTML.p { HTML.text("The value may be undefined, 5 ** 2 is 25.") }
                    HTML.el(.pre) { HTML.el(.code) { HTML.span { HTML.text(#"<p id="sound">**bold** {{name}}</p>"#) } } }
                    HTML.div(["aria-labelledby": "sound", "aria-controls": "made-when-opened"]) { HTML.text("A panel") }
                    HTML.a("/naar/lead", ["rel": "noopener sponsored"]) { HTML.text("Lead") }
                    HTML.a("https://elsewhere.example/") { HTML.text("Elsewhere") }
                },
            ]
        default:
            return [
                HTML.el(.header) { HTML.a("/broken/") { HTML.text("Broken") } },
                HTML.main { HTML.h1 { HTML.text("Home") } },
            ]
        }
    }

    static func tree(
        in environment: BuildEnvironment,
        internalLink: Bool = false
    ) throws -> ArtifactTree {
        try artifactTree(
            in: environment,
            materialization: .init(paths: .standard, head: Site.Head(siteName: "Integrity", language: "en"))
        ) { page, _ in
            PageRenderOutput(
                document: HTMLDocument(attributes: .empty, head: [], body: body(page, internalLink: internalLink)),
                head: DocumentHead(description: page.summary, structuredData: data(page))
            )
        }
    }
}

extension ConstructorsFlowSuite {
    static let siteIntegrity =
        TestFlow(
            "site-integrity",
            title: "The integrity checks find double ids, dead references, source shown as text, split entities, menu-only pages and unmarked paid links",
            tags: ["constructors", "site", "diagnostics", "integrity"]
        ) {
            Step(
                "a page that breaks them gets every finding; one that doesn't gets none"
            ) {
                let evaluation = FixtureIntegrity.evaluate(try FixtureIntegrity.tree(in: .public), in: .public, settings: FixtureIntegrity.settings)
                func messages(_ rule: Site.DiagnosticRule, _ page: String?) -> [String] {
                    evaluation.findings.filter { $0.rule == rule && $0.page == page }.map(\.message)
                }

                for rule in [Site.DiagnosticRule.duplicateID, .danglingReference, .unrendered, .chromeOnly, .externalInsecure, .sponsoredLink] {
                    try Expect.equal(messages(rule, "/broken/").count, 1, "broken.\(rule.rawValue)")
                    try Expect.equal(messages(rule, "/sound/"), [], "sound.\(rule.rawValue)")
                    try Expect.true(evaluation.checks.contains { $0.rule == rule && $0.pages.contains("/sound/") }, "sound.ran.\(rule.rawValue)")
                }

                let shown = messages(.unrendered, "/broken/").joined()
                try Expect.true(shown.contains("**bold**") && shown.contains("{{name") && shown.contains("undefined"), "unrendered.all")
                try Expect.true(messages(.danglingReference, "/broken/").first?.contains(#"aria-labelledby="nowhere""#) == true, "dangling.names-it")
                try Expect.true(messages(.sponsoredLink, "/broken/").first?.contains("2 of 2") == true, "sponsored.declared-and-by-form")
                try Expect.true(!evaluation.findings.contains { Site.DiagnosticRule.integrity.contains($0.rule) && $0.severity == .error }, "integrity.never-error")
            }

            Step(
                "one @id is one entity: conflicts and dead references, not another site's"
            ) {
                let evaluation = FixtureIntegrity.evaluate(try FixtureIntegrity.tree(in: .public), in: .public)
                let entities = evaluation.findings.filter { $0.rule == .entityConsistent }.map(\.message)
                try Expect.equal(entities.count, 3, "entities.count")
                try Expect.true(entities.contains { $0.contains("different types") }, "entities.type")
                try Expect.true(entities.contains { $0.contains("telephone") }, "entities.telephone")
                try Expect.true(entities.contains { $0.contains("#nobody") }, "entities.dangling")
                try Expect.true(!evaluation.findings.contains { $0.rule == .schemaWebsite }, "website.present")
            }

            Step(
                "a home page gets a WebSite from the head's name; one it wrote itself stays the only one"
            ) {
                let head = Site.Head(siteName: "Integrity Docs", language: "nl")
                let made = try Expect.notNil(FixtureIntegrity.website(for: FixtureIntegrity.home, head: head, written: []), "website.made").rendered()
                try Expect.true(made.contains(#""name":"Integrity Docs""#), "website.name")
                try Expect.true(made.contains(#""url":"https://integrity.example/""#), "website.url")
                try Expect.true(!made.contains("publisher"), "website.no-profile-no-publisher")
                try Expect.true(FixtureIntegrity.website(for: FixtureIntegrity.sound, head: head, written: []) == nil, "website.home-only")

                let tree = try FixtureIntegrity.tree(in: .public)
                guard case .document(let document)? = tree.entries.first(where: { $0.path.rendered(asRootPath: false) == "index.html" })?.artifact else {
                    try Expect.true(false, "website.home-present")
                    return
                }
                try Expect.equal(document.render().components(separatedBy: #""@type":"WebSite""#).count, 2, "website.once")
            }

            Step(
                "an address on our own network stops a public build, not a test build"
            ) {
                do {
                    _ = try FixtureIntegrity.tree(in: .public, internalLink: true)
                    try Expect.true(false, "internal-host.gates")
                } catch let failure as Site.DiagnosticsFailure {
                    try Expect.true(failure.findings.contains { $0.rule == .internalHost && $0.page == "/broken/" && $0.severity == .error }, "internal-host.error")
                }
                let test = FixtureIntegrity.evaluate(try FixtureIntegrity.tree(in: .test, internalLink: true), in: .test)
                try Expect.true(!test.findings.contains { $0.rule == .internalHost }, "internal-host.test-build")
            }

            Step(
                "the measurements: elements, inline sizes, text share, links from content"
            ) {
                let metrics = FixtureIntegrity.evaluate(try FixtureIntegrity.tree(in: .public), in: .public).metrics
                let sound = try Expect.notNil(metrics["/sound/"], "metrics.sound")
                try Expect.equal(sound.h1, "Sound", "metrics.h1")
                try Expect.equal(sound.canonical, "https://integrity.example/sound/", "metrics.canonical")
                try Expect.true((sound.elements ?? 0) > 10, "metrics.elements")
                try Expect.true((metrics["/"]?.inlineScriptBytes ?? 0) > 100, "metrics.inline-scripts")
                try Expect.true((sound.textShare ?? 0) > 0 && (sound.textShare ?? 1) < 1, "metrics.text-share")
                try Expect.equal(sound.contentInlinks, 1, "metrics.content-inlinks")
                try Expect.equal(metrics["/broken/"]?.inlinks, 1, "metrics.inlinks")
                try Expect.equal(metrics["/broken/"]?.contentInlinks, 0, "metrics.menu-only")
            }

            Step(
                "against an earlier build: a lost term, h1, description or canonical, and much more weight; an older report still reads"
            ) {
                // read as an older report's, which lacks the newer figures
                func metrics(_ title: String, h1: String?, description: String, canonical: String?, bytes: Int) throws -> Site.PageMetrics {
                    let old = #"{"words":100,"introWords":10,"title":"\#(title)","description":"\#(description)","titleLength":\#(title.count),"descriptionLength":\#(description.count),"htmlBytes":1000,"pageBytes":\#(bytes),"schemaTypes":[]}"#
                    var metrics = try JSONDecoder().decode(Site.PageMetrics.self, from: Data(old.utf8))
                    try Expect.equal(metrics.canonical, nil, "regress.older-report")
                    metrics.h1 = h1
                    metrics.canonical = canonical
                    return metrics
                }
                let tree = try FixtureIntegrity.tree(in: .public)
                func report(_ metrics: Site.PageMetrics) -> Site.BuildReport {
                    let evaluation = Site.Evaluation(findings: [], checks: [], metrics: ["/sound/": metrics])
                    return FixtureIntegrity.buildReport(in: .public, evaluation: evaluation, publicEvaluation: evaluation, tree: tree)
                }
                let before = report(try metrics("Sound advice", h1: "Sound", description: "About", canonical: "a", bytes: 400_000))
                func rules(_ after: Site.PageMetrics) -> Set<Site.DiagnosticRule> {
                    Set(Site.ReportComparison(report(after), against: before, label: "previous build").regressions.map(\.rule))
                }
                try Expect.equal(
                    rules(try metrics("Advice", h1: nil, description: "", canonical: "b", bytes: 600_000)),
                    [.regressTitle, .regressHeading, .regressDescription, .regressCanonical, .regressWeight],
                    "regress.all"
                )
                try Expect.equal(rules(try metrics("Good sound advice", h1: "The sound page", description: "New", canonical: "a", bytes: 450_000)), [], "regress.rewording")
            }
        }
}
