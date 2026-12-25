@_spi(Testing) import Constructors
import CSS
import Foundation
import HTML
import Primitives
import TestFlows

/// A site with a listed page, an unlisted one, an excluded one and an
/// internal one, inspected by a minimal panel.
private enum FixtureInspected: Site.Declaring {
    static let host = "inspected.example"

    static let home = Site.Page(FixtureInspected.self, path: [], title: "Home", summary: "Home")
    static let about = Site.Page(FixtureInspected.self, path: ["about"], title: "About", summary: "About us")
    static let support = Site.Page(FixtureInspected.self, path: ["support"], title: "Support", summary: "Help")
    static let terms = Site.Page(FixtureInspected.self, path: ["terms"], title: "Terms", summary: "Terms", listing: .unlisted)
    static let lab = Site.Page(FixtureInspected.self, path: ["lab"], title: "Lab", summary: "Internal", audience: .internal)

    static var pages: [Site.Page] {
        [home, about, support, terms, lab]
    }

    static var navigation: Site.Navigation {
        .init([.exclude(support, because: "in the footer")])
    }

    static let inspection = Site.Inspection(
        panel: { report, page in
            [
                HTML.div([Site.Inspection.marker: "", "class": "inspector"]) {
                    HTML.h1 { HTML.text("Inspector") }
                    for other in report.pages {
                        HTML.a(other.href) { HTML.text(other.title) }
                    }
                    HTML.p { HTML.text("\(report.findings(for: page.href).count) findings") }
                }
            ]
        },
        page: { report in
            HTMLDocument(attributes: .empty, head: [], body: [HTML.h1 { HTML.text(report.host) }])
        },
        stylesheet: CSSStyleSheet(rules: [CSS.rule(".inspector", CSS.decl("position", "fixed"))]),
        script: "/* copy */"
    )

    static func tree(
        in environment: BuildEnvironment
    ) throws -> ArtifactTree {
        let tree = try artifactTree(
            in: environment,
            materialization: .init(paths: .standard, head: Site.Head(siteName: "Inspected", language: "en"))
        ) { page, _ in
            PageRenderOutput(
                document: HTMLDocument(
                    attributes: .empty,
                    head: [],
                    body: [
                        HTML.h1 { HTML.text(page.title) },
                        HTML.a("/") { HTML.text("Home") },
                        HTML.a("/about/") { HTML.text("About") },
                        HTML.a("/about/#missing") { HTML.text("lees meer") },
                        HTML.img(src: "/nowhere.png", alt: "", ["class": "x"]),
                    ]
                ),
                head: DocumentHead(description: page.summary)
            )
        }
        return try inspected(tree, in: environment, inspection: inspection) {
            try Self.tree(in: .public)
        }
    }
}

extension ConstructorsFlowSuite {
    static let siteInspection =
        TestFlow(
            "site-inspection",
            title: "The inspector is in builds with .inspection only, reports pages and both builds' findings, and build.leak keeps it out",
            tags: ["constructors", "site", "inspection", "diagnostics"]
        ) {
            Step(
                "a test build carries the panel, /_build/ and the report"
            ) {
                let tree = try FixtureInspected.tree(in: .test)
                let paths = Set(tree.entries.map { $0.path.rendered(asRootPath: false) })
                try Expect.true(paths.contains("_build/index.html") && paths.contains("_build/report.json") && paths.contains("_build/inspector.css") && paths.contains("_build/inspector.js"), "inspection.files")

                guard case .document(let document)? = tree.entries.first(where: { $0.path.rendered(asRootPath: false) == "about/index.html" })?.artifact else {
                    try Expect.true(false, "inspection.about-present")
                    return
                }
                let about = document.render()
                try Expect.true(about.contains(Site.Inspection.marker), "inspection.panel")
                try Expect.true(about.contains(Site.Inspection.stylesheetHref), "inspection.stylesheet-linked")

                // the panel's own h1 and links don't count
                let findings = FixtureInspected.diagnose(tree, in: .test)
                try Expect.true(!findings.contains { $0.rule == .headingOne }, "inspection.panel-skipped")
                try Expect.true(findings.contains { $0.rule == .orphan && $0.page == "/support/" }, "inspection.panel-links-not-inbound")
            }

            Step(
                "the report: audience, listing, menu status, both builds' findings"
            ) {
                let tree = try FixtureInspected.tree(in: .test)
                guard case .text(let json)? = tree.entry(.text(.init(rawPath: "_build/report.json")))?.artifact else {
                    try Expect.true(false, "inspection.report-present")
                    return
                }
                let report = try JSONDecoder().decode(Site.BuildReport.self, from: Data(json.utf8))
                try Expect.equal(report.environment, "test", "report.environment")
                try Expect.equal(report.page("/about/")?.navigation, .menu(trail: ["About"]), "report.menu")
                try Expect.equal(report.page("/support/")?.navigation, .excluded(reason: "in the footer"), "report.excluded")
                try Expect.equal(report.page("/terms/")?.navigation, .unlisted, "report.unlisted")
                try Expect.equal(report.page("/lab/")?.navigation, .internal, "report.internal")
                try Expect.equal(report.page("/lab/")?.inBuild, true, "report.internal-in-test")
                try Expect.true(report.publicFindings != nil, "report.public-findings")
                try Expect.equal(Set(Site.DiagnosticRule.catalog).count, Site.DiagnosticRule.catalog.count, "report.catalog-unique")
                try Expect.true(Site.DiagnosticRule.catalog.allSatisfy { $0.explanation != $0.rawValue }, "report.catalog-explained")
                try Expect.true(report.publicFindings?.contains { $0.rule == .orphan && $0.page == "/support/" } == true, "report.public-orphan")
            }

            Step(
                "a public build has none of it; build.leak catches one that does"
            ) {
                var tree = try FixtureInspected.tree(in: .public)
                try Expect.true(!tree.entries.contains { $0.path.rendered(asRootPath: false).hasPrefix("_build/") }, "inspection.none-public")

                try tree.add(.text("{}"), as: .text(.init(rawPath: "_build/report.json")))
                let findings = FixtureInspected.diagnose(tree, in: .public)
                try Expect.true(findings.contains { $0.rule == .buildLeak && $0.severity == .error }, "inspection.leak-error")
            }

            Step(
                "the standards run, record what they ran on, and only warn or advise"
            ) {
                let tree = try FixtureInspected.tree(in: .public)
                let evaluation = FixtureInspected.evaluate(tree, in: .public)
                let ran = Set(evaluation.checks.map(\.rule))
                try Expect.true(Site.DiagnosticRule.standards.allSatisfy { [.napConsistent, .schemaBreadcrumb, .schemaParse, .openGraphURL, .titleFrontLoaded, .termTitle, .termHeading, .termIntro, .termCannibalization, .schemaExpected,
                    // need JSON-LD, images or long pages, which this fixture hasn't
                    .schemaRequired, .schemaRecommended, .schemaIneligible, .schemaNotVisible, .lcpImage, .lcpPriority, .imageDistortion, .nearDuplicate, .similar,
                    // need articles in JSON-LD, or images named in metadata
                    .bylineDate, .articleType, .schemaAuthor, .schemaAuthorLink, .schemaDates, .metaImage,
                    // need JSON-LD, or paid links
                    .entityConsistent, .sponsoredLink,
                    // need a sitemap, and revisions
                    .sitemapDates, .revisionsValid, .revisionsPending].contains($0)
                    // the conversion checks run on pages of a converting kind: their own flow
                    || Site.DiagnosticRule.conversion.contains($0) || ran.contains($0) }, "standards.ran")
                try Expect.true(evaluation.checks.first { $0.rule == .titleLength }?.pages.contains("/about/") == true, "standards.applied-pages")
                func has(_ rule: Site.DiagnosticRule) -> Bool { evaluation.findings.contains { $0.rule == rule && $0.page == "/about/" } }
                try Expect.true(has(.fragment), "standards.fragment")
                try Expect.true(has(.anchorGeneric), "standards.anchor-generic")
                try Expect.true(has(.assetBroken), "standards.asset-broken")
                try Expect.true(has(.imageDimensions), "standards.image-dimensions")
                try Expect.true(!has(.imageAlt), "standards.empty-alt-ok")
                try Expect.true(evaluation.findings.contains { $0.rule == .declared && $0.page == "/about/" && $0.severity == .notice }, "standards.needs-declaration")

                // marked-up values against what the page shows
                let offer = #"{"@context":"https://schema.org","@graph":[{"@type":"Service","name":"Reactiviteit","offers":[{"@type":"Offer","name":"Hybride","price":525,"priceCurrency":"EUR"},{"@type":"Offer","name":"Online","price":52.5}]},{"@type":"PostalAddress","streetAddress":"Dorpsstraat 1","postalCode":"1234 AB"},{"@type":"Organization","telephone":"+31 6 12345678"}]}"#
                let shown = "Reactiviteit. Hybride: € 525 per module. Online € 52,50. Dorpsstraat 1, 1234AB. Bel 06-12 34 56 78"
                try Expect.equal(FixtureInspected.invisibleValues(jsonLD: offer, text: shown), [], "standards.visible-all")
                let hidden = FixtureInspected.invisibleValues(jsonLD: offer, text: "Reactiviteit. Hybride € 600")
                try Expect.true(hidden.contains { $0.contains("price 525") } && hidden.contains { $0.contains("Online") } && hidden.contains { $0.contains("telephone") } && hidden.contains { $0.contains("postcode") }, "standards.not-visible")

                let catalog = #"{"@type":"LocalBusiness","telephone":"06 12345678","hasOfferCatalog":{"@type":"OfferCatalog","itemListElement":[{"@type":"Offer","itemOffered":{"@type":"Service","name":"Puppytraining"}}]}}"#
                try Expect.equal(FixtureInspected.invisibleValues(jsonLD: catalog, text: "Bel 06 12345678"), [], "standards.catalog-not-page-content")

                // opening hours are contact details: on the page, in any usual form
                let hours = #"{"@type":"LocalBusiness","openingHoursSpecification":[{"@type":"OpeningHoursSpecification","dayOfWeek":["Monday"],"opens":"09:00","closes":"21:00"}]}"#
                try Expect.equal(FixtureInspected.invisibleValues(jsonLD: hours, text: "Elke dag 9:00 – 21:00"), [], "standards.hours-visible")
                try Expect.equal(FixtureInspected.invisibleValues(jsonLD: hours, text: "Open van 09.00 tot 21.00"), [], "standards.hours-dotted")
                try Expect.equal(FixtureInspected.invisibleValues(jsonLD: hours, text: "Bel ons"), ["opens 09:00 isn't on the page", "closes 21:00 isn't on the page"], "standards.hours-hidden")

                // near-duplicates: a city page inside a service page
                let service = (0..<60).map { "zin \($0) over training van honden in de regio" }.joined(separator: ". ")
                let city = (0..<40).map { "zin \($0) over training van honden in de regio" }.joined(separator: ". ")
                let other = (0..<60).map { "alinea \($0) gaat over iets heel anders dan honden" }.joined(separator: ". ")
                try Expect.true(FixtureInspected.likeness(city, service).contained >= 0.8, "standards.contained")
                try Expect.true(FixtureInspected.likeness(service, other).jaccard < 0.1, "standards.distinct")
                let kinds = Site.Page(FixtureInspected.self, path: ["x"], title: "X", kind: .article, terms: ["x"])
                try Expect.equal(kinds.kind?.expectedSchema.first, "Article", "standards.kind-schema")
                try Expect.true(
                    !evaluation.findings.contains { Site.DiagnosticRule.standards.contains($0.rule) && $0.severity == .error },
                    "standards.never-error"
                )
                try Expect.equal(evaluation.metrics["/about/"]?.schemaTypes, [], "standards.metrics")
            }

            Step(
                "a site can promote a standard to an error, which then gates its build; thresholds are the site's"
            ) {
                let promoted = Site.Diagnostics(severities: [.titleLength: .error])
                try Expect.true(promoted.promotesStandards(in: .public), "promotion.detected")
                try Expect.true(!Site.Diagnostics.default.promotesStandards(in: .public), "promotion.default-off")

                let tree = try FixtureInspected.tree(in: .public)
                let strict = FixtureInspected.diagnose(tree, in: .public, settings: promoted)
                try Expect.true(strict.contains { $0.rule == .titleLength && $0.severity == .error }, "promotion.error")

                // the gate is the build's last step, on the finished tree
                do {
                    _ = try FixtureInspected.inspected(tree, in: .public, inspection: FixtureInspected.inspection, settings: promoted) { tree }
                    try Expect.true(false, "promotion.gates")
                } catch let failure as Site.DiagnosticsFailure {
                    try Expect.true(failure.findings.contains { $0.rule == .titleLength && $0.severity == .error }, "promotion.gate-finding")
                }

                let loose = Site.Diagnostics(thresholds: .init(titleLength: 1...200))
                try Expect.true(!FixtureInspected.diagnose(tree, in: .public, settings: loose).contains { $0.rule == .titleLength }, "thresholds.per-site")
            }

            Step(
                "a kept history compares a build with the previous one and live"
            ) {
                let directory = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("constructors-history-\(UUID().uuidString)")
                let history = Site.ReportHistory(directory: directory)
                let tree = try FixtureInspected.tree(in: .public)
                let clean = Site.Evaluation(findings: [], checks: [], metrics: [:])
                let broken = Site.Evaluation(
                    findings: [Site.Diagnostic(rule: .titleLength, severity: .warning, page: "/about/", message: "short")],
                    checks: [],
                    metrics: [:]
                )
                let first = FixtureInspected.buildReport(in: .test, evaluation: clean, publicEvaluation: clean, tree: tree)
                let second = FixtureInspected.buildReport(in: .test, evaluation: broken, publicEvaluation: broken, tree: tree)

                let recordedFirst = try history.record(first)
                try Expect.true(recordedFirst.comparisons.isEmpty, "history.first-has-none")
                let recordedSecond = try history.record(second)
                let previous = recordedSecond.comparisons.first { $0.against == "previous build" }
                try Expect.equal(previous?.added.map(\.rule), [.titleLength], "history.added")
                // a restart with the same build keeps the comparison
                let again = try history.record(second)
                try Expect.equal(again.comparisons.first?.added.count, 1, "history.restart-keeps")
                try Expect.true(history.load(FixtureInspected.host, "latest") != nil, "history.saved")
            }
        }
}
