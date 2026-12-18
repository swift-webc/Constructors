@_spi(Testing) import Constructors
import Foundation
import Primitives
import HTML
import TestFlows

/// A site whose home page breaks the conversion guide and whose service page
/// follows it; an article is out of scope.
private enum FixtureConversion: Site.Declaring {
    static let host = "conversion.example"

    static let home = Site.Page(FixtureConversion.self, path: [], title: "Home", summary: "Home", kind: .home)
    static let service = Site.Page(FixtureConversion.self, path: ["training"], title: "Training", summary: "Training", kind: .service)
    static let contact = Site.Page(FixtureConversion.self, path: ["contact"], title: "Contact", summary: "Contact", kind: .contact)
    static let article = Site.Page(FixtureConversion.self, path: ["blog"], title: "Blog", summary: "Blog", kind: .article)

    static var pages: [Site.Page] {
        [home, service, contact, article]
    }

    static let rail = ".rail { display: grid; grid-auto-flow: column; overflow-x: auto; scroll-snap-type: x mandatory; } .ticker { animation: slide 20s linear infinite; }"

    static func menu() -> any HTMLNode {
        HTML.header {
            HTML.nav {
                HTML.el(.ul) {
                    for label in ["Home", "Training", "Contact", "Blog", "Over", "Prijzen", "Regio", "Vragen"] {
                        HTML.li { HTML.a("/") { HTML.text(label) } }
                    }
                }
            }
        }
    }

    static func body(_ page: Site.Page) -> [any HTMLNode] {
        switch page.path {
        case []:
            // a question h1, no proof or action up front, label headings,
            // reviews in a rail, a fat form under "Neem contact op"
            return [
                menu(),
                HTML.main {
                    HTML.el(.h1) { HTML.text("Wil je een betere hond?") }
                    HTML.p { HTML.text("Wij trainen honden. Wij helpen eigenaren. Wij zijn de beste.") }
                    HTML.h2 { HTML.text("Wat klanten zeggen") }
                    HTML.div(["class": "rail"]) {
                        HTML.blockquote { HTML.text("Top!") }
                        HTML.blockquote { HTML.text("Aanrader.") }
                    }
                    HTML.h2 { HTML.text("Onze diensten") }
                    HTML.p { HTML.text("Nog maar 2 plekken deze maand.") }
                    HTML.h2 { HTML.text("Transformeer je hond") }
                    HTML.p { HTML.text("Uitleg.") }
                    HTML.h2 { HTML.text("Neem contact op") }
                    HTML.form(["id": "intake"]) {
                        HTML.input(["name": "voornaam", "type": "text"])
                        HTML.input(["name": "achternaam", "type": "text"])
                        HTML.input(["name": "telefoon", "type": "tel"])
                        HTML.input(["name": "email", "type": "email"])
                        HTML.input(["name": "hond", "type": "text"])
                        HTML.input(["name": "trap", "type": "text", "tabindex": "-1"])
                        HTML.input(["name": "akkoord", "type": "checkbox"])
                        HTML.button(["type": "submit"]) { HTML.text("Verzenden") }
                    }
                },
            ]
        case ["training"]:
            // the guide's shape: outcome h1 with a number, proof and an action
            // up front, a claim heading, attributed proof, FAQ, a closer
            return [
                HTML.main {
                    HTML.el(.h1) { HTML.text("Binnen 6 weken een hond die rustig blijft bij andere honden") }
                    HTML.p { HTML.text("Je leert stap voor stap wat jouw hond nodig heeft.") }
                    HTML.p { HTML.text("4,9 van de 5 uit 120 beoordelingen. 800+ honden getraind.") }
                    HTML.a("#aanvraag") { HTML.text("Plan je gratis kennismaking") }
                    HTML.h2 { HTML.text("Eigenaren die nu ontspannen wandelen") }
                    HTML.figure {
                        HTML.blockquote { HTML.text("Eindelijk rust op straat.") }
                        HTML.figcaption { HTML.text("Sanne, met Max") }
                    }
                    HTML.h2 { HTML.text("Veelgestelde vragen") }
                    HTML.el(.details) { HTML.el(.summary) { HTML.text("Kost het veel?") } }
                    HTML.h2 { HTML.text("Begin deze week aan rustige wandelingen") }
                    HTML.div(["id": "aanvraag"]) {
                        HTML.form {
                            HTML.input(["name": "naam", "type": "text"])
                            HTML.input(["name": "email", "type": "email"])
                            HTML.p { HTML.text("Vrijblijvend: je hoort binnen 24 uur van ons.") }
                            HTML.button(["type": "submit"]) { HTML.text("Vraag je plan aan") }
                        }
                    }
                },
            ]
        default:
            return [
                HTML.main {
                    HTML.el(.h1) { HTML.text(page.title) }
                    HTML.h2 { HTML.text("Onze diensten") }
                },
            ]
        }
    }

    static func tree(
        in environment: BuildEnvironment
    ) throws -> ArtifactTree {
        try artifactTree(
            in: environment,
            materialization: .init(paths: .standard, head: Site.Head(siteName: "Conversion", language: "nl"))
        ) { page, _ in
            PageRenderOutput(
                document: HTMLDocument(
                    attributes: .empty,
                    head: [HTML.style(rail)],
                    body: body(page)
                ),
                head: DocumentHead(description: page.summary)
            )
        }
    }
}

extension ConstructorsFlowSuite {
    static let siteConversion =
        TestFlow(
            "site-conversion",
            title: "The conversion checks run on pages that ask the visitor to act, find what the guide warns about, and only warn or advise",
            tags: ["constructors", "site", "diagnostics", "conversion"]
        ) {
            Step(
                "a page that breaks the guide gets its findings; one that follows it doesn't"
            ) {
                let tree = try FixtureConversion.tree(in: .public)
                let evaluation = FixtureConversion.evaluate(tree, in: .public)
                func has(_ rule: Site.DiagnosticRule, _ page: String) -> Bool {
                    evaluation.findings.contains { $0.rule == rule && $0.page == page }
                }
                func ran(_ rule: Site.DiagnosticRule, _ page: String) -> Bool {
                    evaluation.checks.contains { $0.rule == rule && $0.pages.contains(page) }
                }

                for rule: Site.DiagnosticRule in [
                    .conversionHeadlineQuestion, .conversionHeadlineSpecific, .conversionLabelHeadings, .conversionBuzzwords,
                    .conversionActionLabels, .conversionYouWe, .conversionHeroAction, .conversionHeroProof,
                    .conversionFormHeading, .conversionFormReducer, .conversionFormFields,
                    .conversionProofCarousel, .conversionProofAttribution, .conversionScarcity, .conversionFAQ,
                ] {
                    try Expect.true(has(rule, "/"), "home.\(rule.rawValue)")
                }
                let fields = evaluation.findings.filter { $0.rule == .conversionFormFields && $0.page == "/" }.map(\.message)
                try Expect.true(fields.contains { $0.contains("5 fields") }, "home.fields-counted-without-honeypot-and-consent")
                try Expect.true(fields.contains { $0.contains("first and last") }, "home.fields-split-name")
                try Expect.true(fields.contains { $0.contains("phone before email") }, "home.fields-order")
                try Expect.true(evaluation.findings.contains { $0.rule == .conversionProofCarousel && $0.page == "/" && $0.message.contains("holds 2 reviews") }, "home.carousel-counts-cards")
                try Expect.true(evaluation.findings.contains { $0.rule == .conversionNavigation && $0.message.contains("8 items") }, "site.navigation-size")
                try Expect.true(evaluation.findings.contains { $0.rule == .conversionNavigation && $0.message.contains("home") }, "site.navigation-home")
                try Expect.true(evaluation.findings.contains { $0.rule == .conversionMotion && $0.message.contains("endless") }, "site.motion")

                let clean = evaluation.findings.filter { $0.page == "/training/" && Site.DiagnosticRule.conversion.contains($0.rule) }
                try Expect.equal(clean.map(\.rule.rawValue), [], "service.clean")
                try Expect.true(ran(.conversionHeroProof, "/training/") && ran(.conversionCloser, "/training/"), "service.ran")

                // kinds that don't convert are out of scope; contact pages need no extra form
                try Expect.true(!evaluation.checks.contains { Site.DiagnosticRule.conversion.contains($0.rule) && $0.pages.contains("/blog/") }, "article.not-applicable")
                try Expect.true(!ran(.conversionOnPageForm, "/contact/"), "contact.no-onpage-form-check")
            }

            Step(
                "they never error, and a page can opt out of one with a reason"
            ) {
                let tree = try FixtureConversion.tree(in: .public)
                let findings = FixtureConversion.diagnose(tree, in: .public)
                try Expect.true(
                    !findings.contains { Site.DiagnosticRule.conversion.contains($0.rule) && $0.severity == .error },
                    "conversion.never-error"
                )
                try Expect.true(findings.contains { $0.rule == .conversionFAQ && $0.severity == .notice }, "conversion.advisory-notice")
                try Expect.true(findings.contains { $0.rule == .conversionLabelHeadings && $0.severity == .warning }, "conversion.warning")
                try Expect.true(Site.DiagnosticRule.conversion.allSatisfy { $0.explanation != $0.rawValue && Site.DiagnosticRule.catalog.contains($0) }, "conversion.catalogued")

                let excepted = Site.Diagnostics(exceptions: [.init(.conversionHeadlineQuestion, pages: ["/"], because: "the h1 is a problem picker")])
                let kept = FixtureConversion.diagnose(tree, in: .public, settings: excepted)
                try Expect.true(!kept.contains { $0.rule == .conversionHeadlineQuestion && $0.page == "/" }, "conversion.exception")
            }

            Step(
                "the helpers: reading ease, rails from CSS, proof kinds"
            ) {
                try Expect.true(FixtureConversion.sidewaysClassNames(FixtureConversion.rail).contains("rail"), "helpers.rail")
                try Expect.true(!FixtureConversion.sidewaysClassNames(".grid { display: grid; overflow: hidden }").contains("grid"), "helpers.no-rail")
                try Expect.equal(FixtureConversion.proofKindNames("4,9 van de 5 · 120 beoordelingen · 15 jaar"), ["a rating", "a review count", "years"], "helpers.proof")
                let plain = Array(repeating: "Je hond leert rustig lopen. Dat gaat snel.", count: 20).joined(separator: " ")
                let dense = Array(repeating: "Gedragsproblematische ontwikkelingsstoornissen veroorzaken buitengewoon ingewikkelde interactiepatronen tussen eigenaar en hond gedurende langdurige behandeltrajecten.", count: 10).joined(separator: " ")
                try Expect.true((FixtureConversion.readingEaseScore(plain) ?? 0) > 60, "helpers.ease-plain")
                try Expect.true((FixtureConversion.readingEaseScore(dense) ?? 100) < 60, "helpers.ease-dense")
            }
        }
}
