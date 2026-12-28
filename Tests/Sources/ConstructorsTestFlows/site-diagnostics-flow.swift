import Constructors
import Foundation
import HTML
import Primitives
import TestFlows

/// A small site with one of each problem the first rules catch.
private enum FixtureDiagnosed: Site.Declaring {
    static let host = "diagnosed.example"

    static let home = Site.Page(FixtureDiagnosed.self, path: [], title: "Home", summary: "The home")
    static let about = Site.Page(FixtureDiagnosed.self, path: ["about"], title: "About", summary: "About us", file: .text(.html))
    static let twin = Site.Page(FixtureDiagnosed.self, path: ["twin"], title: "About", summary: "A twin")
    static let bare = Site.Page(FixtureDiagnosed.self, path: ["bare"], title: "Bare")
    static let hidden = Site.Page(FixtureDiagnosed.self, path: ["hidden"], title: "Hidden", summary: "Internal", audience: .internal)
    static let lonely = Site.Page(FixtureDiagnosed.self, path: ["lonely"], title: "Lonely", summary: "Nobody links here")

    static var pages: [Site.Page] {
        [home, about, twin, bare, hidden, lonely]
    }

    static func links(for page: Site.Page) -> [String] {
        switch page.href {
        case "/": return ["/about.html", "/twin/", "/bare/", "/about", "/nowhere/"]
        case "/bare/": return ["/hidden/"]
        default: return ["/"]
        }
    }

    static func tree(
        in environment: BuildEnvironment,
        diagnostics: Site.Diagnostics = .default
    ) throws -> ArtifactTree {
        try artifactTree(
            in: environment,
            materialization: .init(paths: .standard, head: Site.Head(siteName: "Diagnosed", language: "en")),
            diagnostics: diagnostics
        ) { page, _ in
            let headings: [any HTMLNode] = page.href == "/bare/"
                ? [HTML.h1 { HTML.text("One") }, HTML.h1 { HTML.text("Two") }]
                : [HTML.h1 { HTML.text(page.title) }]
            // the theme's vocabulary: one role the theme doesn't know, one it does
            let roles: [any HTMLNode] = page.href == "/twin/"
                ? [HTML.p(["data-type": "chaptr"]) { HTML.text("Typo") }, HTML.band(.quiet) { HTML.heading(.h2, role: .chapter) { HTML.text("Known") } }]
                : []
            return PageRenderOutput(
                document: HTMLDocument(
                    attributes: .empty,
                    head: [],
                    body: headings + roles + links(for: page).map { href in HTML.a(href) { HTML.text(href) } }
                ),
                head: DocumentHead(description: page.summary)
            )
        }
    }
}

/// An editor's note, inside an element, on the page `noted` names.
private enum FixtureNoted: Site.Declaring {
    struct Note: UnpublishedNode {
        let pending: String

        func render(options: HTMLRenderOptions, indent: Int) -> String {
            "<p \(UnpublishedMark.attribute)>\(pending)</p>"
        }
    }

    static let host = "noted.example"
    static let home = Site.Page(FixtureNoted.self, path: [], title: "Home", summary: "The home")
    static let draft = Site.Page(FixtureNoted.self, path: ["draft"], title: "Draft", summary: "Internal", audience: .internal)

    static var pages: [Site.Page] {
        [home, draft]
    }

    static func tree(
        in environment: BuildEnvironment,
        noted: Site.Page,
        raw: Bool = false
    ) throws -> ArtifactTree {
        try artifactTree(
            in: environment,
            materialization: .init(paths: .standard, head: Site.Head(siteName: "Noted", language: "en")),
            diagnostics: .default
        ) { page, _ in
            let note = Note(pending: "rewrite the example")
            let notes: [any HTMLNode] = page.href != noted.href ? [] : [HTML.div { raw ? HTML.raw([note].snippet()) : note }]
            return PageRenderOutput(
                document: HTMLDocument(attributes: .empty, head: [], body: [HTML.h1 { HTML.text(page.title) }] + notes),
                head: DocumentHead(description: page.summary)
            )
        }
    }
}

extension ConstructorsFlowSuite {
    static let siteDiagnostics =
        Test(
            "site-diagnostics",
            title: "Site diagnostics find what a crawler would, deterministically, and errors fail the build",
            tags: ["constructors", "site", "diagnostics"]
        ) {
            Step(
                "the first rules fire where they should"
            ) {
                let tree = try FixtureDiagnosed.tree(in: .test)
                let findings = FixtureDiagnosed.diagnose(tree, in: .test)
                func has(_ rule: Site.DiagnosticRule, _ page: String) -> Bool {
                    findings.contains { $0.rule == rule && $0.page == page }
                }

                try Expect.true(has(.missingSummary, "/bare/"), "diagnostics.missing-summary")
                try Expect.true(has(.headingOne, "/bare/"), "diagnostics.h1")
                try Expect.true(has(.orphan, "/lonely/"), "diagnostics.orphan")
                try Expect.true(!has(.orphan, "/about.html"), "diagnostics.linked-not-orphan")
                try Expect.true(has(.redirectedLink, "/"), "diagnostics.redirected-link")
                try Expect.true(has(.brokenLink, "/"), "diagnostics.broken-link")
                let vocabulary = findings.filter { $0.rule == .themeVocabulary }
                try Expect.equal(vocabulary.map(\.page), ["/twin/"], "diagnostics.theme-vocabulary-page")
                try Expect.true(vocabulary.first?.message.contains("data-type=\"chaptr\" on <p>") == true, "diagnostics.theme-vocabulary-names-it")
                // test builds aren't indexed: titles are not compared there
                try Expect.true(!findings.contains { $0.rule == .duplicateTitle }, "diagnostics.no-title-check-unindexed")
                try Expect.equal(findings, FixtureDiagnosed.diagnose(tree, in: .test), "diagnostics.deterministic")
            }

            Step(
                "an asset only scripts name is a notice once the tree is content-addressed"
            ) {
                var tree = try FixtureDiagnosed.tree(in: .test)
                try tree.add(.asset(.bytes(Data([1]), extension: "png")), as: .file(.init(rawPath: "assets/images/late.png")))
                try tree.add(.asset(.bytes(Data("load('/assets/images/late.png')".utf8), extension: "js")), as: .file(.init(rawPath: "assets/js/late.js")))
                try Expect.true(
                    !FixtureDiagnosed.diagnose(tree, in: .test).contains { $0.rule == .scriptOnlyAsset },
                    "diagnostics.script-only.off"
                )

                try tree.addressAssetsByContent()
                let notices = FixtureDiagnosed.diagnose(tree, in: .test).filter { $0.rule == .scriptOnlyAsset }
                try Expect.equal(notices.count, 1, "diagnostics.script-only.count")
                try Expect.equal(notices.first?.severity, .notice, "diagnostics.script-only.notice")
                try Expect.true(notices.first?.message.hasPrefix("/assets/images/late.png") == true, "diagnostics.script-only.path")
            }

            Step(
                "an editor's note fails the public build, by its type or in raw markup, and shows in the others"
            ) {
                for raw in [false, true] {
                    do {
                        _ = try FixtureNoted.tree(in: .public, noted: FixtureNoted.home, raw: raw)
                        try Expect.true(false, "diagnostics.note-fails raw:\(raw)")
                    } catch let failure as Site.DiagnosticsFailure {
                        let notes = failure.findings.filter { $0.rule == .unpublishedNode }
                        try Expect.equal(notes.map(\.page), ["/"], "diagnostics.note-page raw:\(raw)")
                        try Expect.true(raw || notes.first?.message.contains("rewrite the example") == true, "diagnostics.note-message")
                    }
                    _ = try FixtureNoted.tree(in: .test, noted: FixtureNoted.home, raw: raw)
                    // on an internal page the public build has nothing to refuse
                    _ = try FixtureNoted.tree(in: .public, noted: FixtureNoted.draft, raw: raw)
                }
            }

            Step(
                "a link to a page the build leaves out fails the public build"
            ) {
                do {
                    _ = try FixtureDiagnosed.tree(in: .public)
                    try Expect.true(false, "diagnostics.public-fails")
                } catch let failure as Site.DiagnosticsFailure {
                    let errors = failure.findings.filter { $0.severity == .error }
                    try Expect.true(errors.contains { $0.rule == .unreachableInBuild && $0.page == "/bare/" }, "diagnostics.unreachable-error")
                    try Expect.true(errors.contains { $0.rule == .duplicateTitle && $0.page == "/twin/" }, "diagnostics.duplicate-title-escalated")
                }
            }

            Step(
                "declared exceptions silence a rule on their pages; stale ones are reported"
            ) {
                let settings = Site.Diagnostics(
                    exceptions: [
                        .init(.duplicateTitle, pages: ["/about.html", "/twin/"], because: "a test of exceptions"),
                        .init(.unreachableInBuild, pages: ["/bare/"], because: "a test of exceptions"),
                        .init(.orphan, pages: ["/about.html"], because: "never fires"),
                    ]
                )
                let tree = try FixtureDiagnosed.tree(in: .public, diagnostics: settings)
                let findings = FixtureDiagnosed.diagnose(tree, in: .public, settings: settings)
                try Expect.true(!findings.contains { $0.rule == .duplicateTitle }, "diagnostics.exception-applies")
                try Expect.true(findings.contains { $0.rule == .staleException && $0.message.contains("never fires") }, "diagnostics.stale-exception")
            }
        }
}
