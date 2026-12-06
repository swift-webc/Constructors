import Constructors
import Foundation
import HTML
import Primitives
import TestFlows

/// A site whose menu differs from its URL tree: two root pages hang under
/// About, one page stays out with a reason, a section nests by path, and
/// unlisted and internal pages exist beside them.
private enum FixtureNavigated: Site.Declaring {
    static let host = "navigated.example"

    static let home = Site.Page(FixtureNavigated.self, path: [], title: "Welcome to the example", summary: "Home")
    static let about = Site.Page(FixtureNavigated.self, path: ["about"], title: "About", summary: "About us")
    static let area = Site.Page(FixtureNavigated.self, path: ["area"], title: "Area", summary: "Where we work")
    static let news = Site.Page(FixtureNavigated.self, path: ["news"], title: "News", summary: "News")
    static let offer = Site.Page(FixtureNavigated.self, path: ["offer"], title: "Offer", summary: "What we offer")
    static let focus = Site.Page(FixtureNavigated.self, path: ["offer", "focus"], title: "Focus", summary: "A focus area")
    static let support = Site.Page(FixtureNavigated.self, path: ["support"], title: "Support", summary: "Help")
    static let legal = Site.Page(FixtureNavigated.self, path: ["legal"], title: "Legal", summary: "Terms", listing: .unlisted)
    static let lab = Site.Page(FixtureNavigated.self, path: ["lab"], title: "Lab", summary: "Internal", audience: .internal)
    static let labPage = Site.Page(FixtureNavigated.self, path: ["lab", "page"], title: "Lab page", summary: "Internal child")

    static var pages: [Site.Page] {
        [home, about, area, news, offer, focus, support, legal, lab, labPage]
    }

    static let docs = URL(string: "https://docs.navigated.example/")!

    static var navigation: Site.Navigation {
        .init([
            .label(home, "Home"),
            .move(area, under: about),
            .move(news, under: about),
            .place(offer, .primary),
            .place(about, .primary),
            .order(nil, [offer, about]),
            .external(label: "Docs", url: docs, placement: .secondary, under: nil),
            .exclude(support, because: "linked from the footer"),
        ])
    }

    static func tree(
        in environment: BuildEnvironment
    ) throws -> ArtifactTree {
        try artifactTree(
            in: environment,
            materialization: .init(paths: .standard, head: Site.Head(siteName: "Navigated", language: "en"))
        ) { page, _ in
            PageRenderOutput(
                document: HTMLDocument(
                    attributes: .empty,
                    head: [],
                    body: [HTML.h1 { HTML.text(page.title) }] + pages.filter { $0 != page && $0.path.first != "lab" }.map { other in
                        HTML.a(other.href) { HTML.text(other.title) }
                    }
                ),
                head: DocumentHead(description: page.summary)
            )
        }
    }
}

extension ConstructorsFlowSuite {
    static let siteNavigation =
        TestFlow(
            "site-navigation",
            title: "Navigation is the projection of listed pages plus declared deltas, checked against the build",
            tags: ["constructors", "site", "navigation"]
        ) {
            Step(
                "the deltas apply: labels, moves, placement, order, externals, exclusions"
            ) {
                let tree = FixtureNavigated.navigationTree(in: .public)

                try Expect.equal(tree.issues, [], "navigation.no-issues")
                try Expect.equal(tree.home?.label, "Home", "navigation.home-label")
                try Expect.equal(tree.items.map(\.label), ["Offer", "About", "Docs"], "navigation.top-level-order")
                try Expect.equal(tree.items.map(\.placement), [.primary, .primary, .secondary], "navigation.placement")
                try Expect.equal(tree.items[0].children.map(\.label), ["Focus"], "navigation.section-by-path")
                try Expect.equal(tree.items[1].children.map(\.label), ["Area", "News"], "navigation.moved-under-about")
                try Expect.equal(tree.items[2].href, FixtureNavigated.docs.absoluteString, "navigation.external-href")
                try Expect.equal(tree.exclusions[FixtureNavigated.support], "linked from the footer", "navigation.exclusion-reason")
            }

            Step(
                "unlisted and internal pages are never in it, in any build"
            ) {
                for environment in [BuildEnvironment.public, .test, .local] {
                    let hrefs = Self.hrefs(FixtureNavigated.navigationTree(in: environment).items)
                    try Expect.true(!hrefs.contains(FixtureNavigated.legal.href), "navigation.no-unlisted.\(environment)")
                    try Expect.true(!hrefs.contains(FixtureNavigated.lab.href), "navigation.no-internal.\(environment)")
                    try Expect.true(!hrefs.contains(FixtureNavigated.labPage.href), "navigation.no-internal-child.\(environment)")
                }
                // the test build's menu is the public one
                try Expect.equal(
                    FixtureNavigated.navigationTree(in: .test).items,
                    FixtureNavigated.navigationTree(in: .public).items,
                    "navigation.test-equals-public"
                )
            }

            Step(
                "trail, section and context from a page"
            ) {
                let tree = FixtureNavigated.navigationTree(in: .public)
                try Expect.equal(tree.trail(to: FixtureNavigated.news).map(\.label), ["About", "News"], "navigation.trail")
                try Expect.equal(tree.trail(to: FixtureNavigated.legal), [], "navigation.trail-unlisted-empty")
                try Expect.equal(tree.section(of: FixtureNavigated.news)?.label, "About", "navigation.section-of-child")
                try Expect.equal(tree.section(of: FixtureNavigated.about)?.label, "About", "navigation.section-of-parent")

                let context = tree.context(for: FixtureNavigated.news)
                try Expect.true(context.showsBreadcrumbs, "navigation.breadcrumbs-deep")
                try Expect.true(!tree.context(for: FixtureNavigated.about).showsBreadcrumbs, "navigation.no-breadcrumbs-top")
                try Expect.true(context.isInTrail(tree.items[1]), "navigation.in-trail")
                try Expect.true(context.isCurrent(tree.items[1].children[1]), "navigation.current")

                let graph = FixtureNavigated.structuredData(for: FixtureNavigated.news, navigation: tree)?.rendered() ?? ""
                try Expect.true(graph.contains("\"BreadcrumbList\"") && graph.contains("\"position\":3,\"name\":\"News\""), "navigation.breadcrumb-jsonld")
                try Expect.true(FixtureNavigated.structuredData(for: FixtureNavigated.about, navigation: tree) == nil, "navigation.no-jsonld-top-level")

                let structure = tree.structure()
                try Expect.equal(structure.roots.map(\.label), ["Home", "Offer", "About", "Docs"], "navigation.structure")
                try Expect.equal(structure.roots[1].placement, .primary, "navigation.structure-placement")
            }

            Step(
                "a delta naming a hidden page is an error that fails the build; a no-op delta is stale"
            ) {
                let broken = Site.Navigation([
                    .move(FixtureNavigated.legal, under: FixtureNavigated.about),
                    .label(FixtureNavigated.lab, "Lab"),
                    .move(FixtureNavigated.about, under: FixtureNavigated.offer),
                    .move(FixtureNavigated.offer, under: FixtureNavigated.about),
                    .label(FixtureNavigated.news, "News"),
                    .place(FixtureNavigated.focus, .primary),
                ])
                let issues = FixtureNavigated.navigationTree(in: .public, navigation: broken).issues
                func has(_ kind: Site.NavigationTree.Issue.Kind, _ page: Site.Page, _ text: String) -> Bool {
                    issues.contains { $0.kind == kind && $0.page == page.href && $0.message.contains(text) }
                }
                try Expect.true(has(.invalid, FixtureNavigated.legal, "unlisted"), "navigation.invalid-unlisted")
                try Expect.true(has(.invalid, FixtureNavigated.lab, "internal"), "navigation.invalid-internal")
                try Expect.true(has(.invalid, FixtureNavigated.offer, "inside"), "navigation.invalid-cycle")
                try Expect.true(has(.stale, FixtureNavigated.news, "title"), "navigation.stale-label")
                try Expect.true(has(.invalid, FixtureNavigated.focus, "top-level"), "navigation.invalid-placement")

                // the site's own deltas are clean, so its build passes
                _ = try FixtureNavigated.tree(in: .public)
                let findings = FixtureNavigated.diagnose(try FixtureNavigated.tree(in: .public), in: .public)
                try Expect.true(!findings.contains { $0.rule == .navigationInvalid }, "navigation.site-clean")
            }
        }

    private static func hrefs(
        _ items: [Site.NavigationTree.Item]
    ) -> [String] {
        items.flatMap { [$0.href] + hrefs($0.children) }
    }
}
