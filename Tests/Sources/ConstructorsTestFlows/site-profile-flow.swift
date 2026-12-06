import Constructors
import DSL
import Foundation
import HTML
import Primitives
import TestFlows

private typealias Profile = Site.Profile

private enum FixtureProfiled: Site.Declaring {
    static let host = "profiled.example"

    static let home = Site.Page(FixtureProfiled.self, path: [], title: "Profiled", summary: "A site with a profile")
    static let contact = Site.Page(FixtureProfiled.self, path: ["contact"], title: "Contact", file: .text(.html))
    static let consult = Site.Page(FixtureProfiled.self, path: ["consult"], title: "Consult", summary: "One session")
    static let other = Site.Page(FixtureProfiled.self, path: ["other"], title: "Other")

    static var pages: [Site.Page] {
        [home, contact, consult, other]
    }

    static let checked: Profile.Day = "2026-11-01"
    static let register = URL(string: "https://register.example/123")!

    static var profile: Site.Profile? {
        Profile(
            identity: .init(
                name: .init("Example Studio", .url(register), verified: checked),
                types: ["LocalBusiness", "ProfessionalService"],
                description: .init("Help with <everything>", .owner("Ada"), verified: checked),
                logo: "/assets/logo.png",
                telephone: .init("+00 1 234", .document("registration"), verified: checked),
                address: .init(
                    .init(street: "Main Street 1", postalCode: "1000 AA", locality: "Sampletown", country: "NL"),
                    .url(register),
                    verified: checked
                ),
                identifiers: [
                    .init(.init("REG", "123"), .url(register), verified: checked),
                    .init(.init("TAX", "XX999"), .document("registration"), verified: checked, visibility: .none),
                ],
                founded: .init("2023-05", .url(register), verified: checked),
                areaServed: .init(["Sampletown", "Elsewhere"], .owner("Ada"), verified: checked),
                profiles: .init([URL(string: "https://social.example/studio")!], .owner("Ada"), verified: checked),
                map: .init(URL(string: "https://maps.example/?cid=1")!, .owner("Ada"), verified: checked),
                geo: .init(.init(latitude: Decimal(string: "52.5")!, longitude: Decimal(string: "4.75")!), .owner("Ada"), verified: checked),
                hours: .init(
                    [.init(days: [.monday, .tuesday], opens: "09:00", closes: "17:30"), .daily(opens: "10:00", closes: "12:00")],
                    .owner("Ada"),
                    verified: checked
                )
            ),
            people: [
                .init(id: "ada", name: "Ada Example", role: "Co-founder", founder: true, image: "/assets/ada.jpg", .init(.owner("Ada"), verified: checked)),
                .init(id: "bo", name: "Bo Example", role: "Helper", .init(.owner("Ada"), verified: "2025-01-01")),
            ],
            services: [
                .init(
                    id: "consult",
                    name: "Consult",
                    summary: "One session to look at the situation.",
                    formats: [.atHome, .online],
                    page: consult,
                    focus: [
                        .init(id: "short", name: "Short", offers: [.init(id: "a", name: "A", price: 60), .init(id: "b", name: "B", price: 40)]),
                    ],
                    .init(.owner("Ada"), verified: checked)
                ),
                .init(
                    id: "secret",
                    name: "Secret",
                    summary: "Not offered yet.",
                    .init(.owner("Ada"), verified: checked, visibility: .none)
                ),
            ],
            timeline: [
                .init(id: "later", date: "2024", kind: .milestone, title: "Later", .init(.owner("Ada"), verified: checked, visibility: .everywhere.adding(.news))),
                .init(id: "news-only", date: "2025-03", kind: .press, title: "In the paper", .init(.owner("Ada"), verified: checked, visibility: [.news, "newsletter"])),
                .init(id: "start", date: "2023-05-02", kind: .founding, title: "Registered", .init(.url(register), verified: checked)),
            ],
            claims: [
                .init(id: "method", title: "Open", statement: "We explain every step.", .init(.owner("Ada"), verified: checked)),
            ]
        )
    }
}

extension ConstructorsFlowSuite {
    static let siteProfile =
        TestFlow(
            "site-profile",
            title: "A site profile is declared once and projected into JSON-LD, facts.json and llms.txt by visibility",
            tags: [
                "constructors",
                "site",
                "profile",
            ]
        ) {
            Step(
                "days parse at their precision and order"
            ) {
                let day: Profile.Day = "2023-11-01"
                try Expect.equal(day.precision, .day, "day.precision.day")
                try Expect.equal(Profile.Day("2023-11").precision, .month, "day.precision.month")
                try Expect.equal(Profile.Day("2023").description, "2023", "day.description.year")
                try Expect.equal(day.description, "2023-11-01", "day.description.day")
                for malformed in ["23", "2023-13", "2023-02-30", "2023-1-x", "", "2023-11-01-02"] {
                    try Expect.throwsError("day.malformed.\(malformed)") {
                        _ = try Profile.Day(malformed)
                    }
                }
                try Expect.true(Profile.Day("2023") < Profile.Day("2023-01"), "day.order.precision")
                try Expect.true(Profile.Day("2023-05") < Profile.Day("2024"), "day.order.year")
            }

            Step(
                "statements cover every part, timeline in date order"
            ) {
                let profile = try Expect.notNil(FixtureProfiled.profile, "profile")
                let ids = profile.statements.map(\.id)
                try Expect.equal(
                    ids,
                    [
                        "identity.name", "identity.description", "identity.founded", "identity.address",
                        "identity.telephone", "identity.identifier.reg", "identity.identifier.tax",
                        "identity.area-served", "identity.profiles", "identity.map", "identity.geo", "identity.hours",
                        "person.ada", "person.bo",
                        "service.consult", "service.secret",
                        "event.start", "event.later", "event.news-only",
                        "claim.method",
                    ],
                    "statements.order"
                )
                let service = try Expect.notNil(profile.statements.first { $0.id == "service.consult" }, "statements.service")
                try Expect.equal(service.statement, "Service: Consult. One session to look at the situation. (at home, online)", "statements.service.text")
                try Expect.equal(profile.statements.last?.statement, "Open: We explain every step.", "statements.claim.title")
            }

            Step(
                "events go to the targets they list: news is opt-in, sites name their own"
            ) {
                let profile = try Expect.notNil(FixtureProfiled.profile, "profile")
                try Expect.equal(profile.events(for: .timeline).map(\.id), ["later", "start"], "targets.timeline")
                try Expect.equal(profile.events(for: .news).map(\.id), ["news-only", "later"], "targets.news")
                try Expect.equal(profile.events(for: "newsletter").map(\.id), ["news-only"], "targets.custom")
                try Expect.true(!profile.factsJSON(site: "https://profiled.example/").contains("In the paper"), "targets.not-in-facts")
            }

            Step(
                "releases map to events by level: inception, major, minor"
            ) {
                let releases = [
                    Profile.Release(major: 0, minor: 1, patch: 0, date: "2025-01-10", title: "First"),
                    Profile.Release(major: 0, minor: 1, patch: 1, date: "2025-02-01", title: "Fix"),
                    Profile.Release(major: 0, minor: 2, patch: 0, date: "2025-06-01", title: "Second"),
                    Profile.Release(major: 1, minor: 0, patch: 0, date: "2026-01-01", title: "Stable"),
                ]
                try Expect.equal(Profile.levels(of: releases[0], among: releases), [.inception, .minor], "release.levels.first")
                try Expect.equal(Profile.levels(of: releases[1], among: releases), [.patch], "release.levels.patch")
                try Expect.equal(Profile.levels(of: releases[3], among: releases), [.major], "release.levels.major")

                let events = Profile.releaseEvents(
                    releases,
                    product: "docs",
                    levels: [.inception, .major],
                    source: .owner("Ada"),
                    verified: "2026-11-01"
                ) { release, levels in
                    levels.contains(.inception) ? "Launched (\(release.version))" : "\(release.version): \(release.title)"
                }
                try Expect.equal(events.map(\.id), ["docs-1.0.0", "docs-0.1.0"], "release.events.filtered")
                try Expect.equal(events.map(\.title), ["1.0.0: Stable", "Launched (0.1.0)"], "release.events.titles")
                try Expect.true(events.allSatisfy { $0.kind == .release && $0.provenance.visibility.contains(.news) && !$0.provenance.visibility.contains(.timeline) }, "release.events.news")
            }

            Step(
                "stale statements are the ones checked longer ago than the review age"
            ) {
                let profile = try Expect.notNil(FixtureProfiled.profile, "profile")
                try Expect.equal(profile.stale(on: "2026-12-01").map(\.id), ["person.bo"], "stale.one")
                try Expect.equal(profile.stale(on: "2027-06-01").count, profile.statements.count, "stale.all")
            }

            Step(
                "facts.json lists visible statements with source and date"
            ) {
                let profile = try Expect.notNil(FixtureProfiled.profile, "profile")
                let facts = profile.factsJSON(site: "https://profiled.example/")
                try Expect.true(facts.contains("\"statement\": \"REG: 123\""), "facts.identifier")
                try Expect.true(facts.contains("\"source\": \"https://register.example/123\""), "facts.source.url")
                try Expect.true(facts.contains("\"source\": \"stated by Ada\""), "facts.source.owner")
                try Expect.true(facts.contains("\"verified\": \"2026-11-01\""), "facts.verified")
                try Expect.true(facts.contains("\"statement\": \"Opening hours: Monday, Tuesday 9:00 – 17:30; Every day 10:00 – 12:00\""), "facts.hours")
                try Expect.true(!facts.contains("XX999"), "facts.hidden.identifier")
                try Expect.true(!facts.contains("Secret"), "facts.hidden.service")
                try Expect.true(facts.contains("\"statement\": \"Description: Help with \\u003ceverything>\""), "facts.escaped")
            }

            Step(
                "JSON-LD: organization, founders, offer catalog; hidden values left out"
            ) {
                let profile = try Expect.notNil(FixtureProfiled.profile, "profile")
                let graph = profile.structuredData(base: URL(string: "https://profiled.example")!).rendered(pretty: false)
                try Expect.true(graph.hasPrefix("{\"@context\":\"https://schema.org\",\"@graph\":[{\"@type\":[\"LocalBusiness\",\"ProfessionalService\"]"), "ld.types")
                try Expect.true(graph.contains("\"@id\":\"https://profiled.example/#organization\""), "ld.organization-id")
                try Expect.true(graph.contains("\"logo\":\"https://profiled.example/assets/logo.png\""), "ld.logo-absolute")
                try Expect.true(graph.contains("\"foundingDate\":\"2023-05\""), "ld.founded")
                try Expect.true(graph.contains("\"hasMap\":\"https://maps.example/?cid=1\""), "ld.map")
                try Expect.true(graph.contains("\"geo\":{\"@type\":\"GeoCoordinates\",\"latitude\":52.5,\"longitude\":4.75}"), "ld.geo")
                try Expect.true(graph.contains("{\"@type\":\"OpeningHoursSpecification\",\"dayOfWeek\":[\"Monday\",\"Tuesday\"],\"opens\":\"09:00\",\"closes\":\"17:30\"}"), "ld.hours")
                try Expect.true(graph.contains("\"priceRange\":\"€40-€60\""), "ld.price-range")
                try Expect.true(graph.contains("\"image\":\"https://profiled.example/assets/ada.jpg\""), "ld.person-image")
                try Expect.true(graph.contains("\"founder\":[{\"@id\":\"https://profiled.example/#person-ada\"}]"), "ld.founder")
                try Expect.true(graph.contains("\"url\":\"https://profiled.example/consult/\""), "ld.service-page")
                try Expect.true(!graph.contains("<"), "ld.no-angle-bracket")
                try Expect.true(!graph.contains("XX999") && !graph.contains("Secret"), "ld.hidden")
                try Expect.true(!graph.contains("Registered"), "ld.no-timeline")
            }

            Step(
                "the site build: JSON-LD on home and opted-in pages, facts.json, profile in llms.txt"
            ) {
                let tree = try FixtureProfiled.artifactTree(
                    materialization: .init(paths: .standard, head: Site.Head(siteName: "Profiled", language: "en")),
                    derived: .standard()
                ) { page, _ in
                    PageRenderOutput(
                        document: HTMLDocument(attributes: .empty, head: [HTML.meta(["charset": "utf-8"]), HTML.title(page.title)], body: [HTML.text(page.title)]),
                        head: DocumentHead(organization: page.path == ["contact"])
                    )
                }
                func text(_ path: String) throws -> String? {
                    guard let entry = tree.entries.first(where: { $0.path.rendered(asRootPath: false) == path }) else { return nil }
                    return String(decoding: try tree.bytes(for: entry.key), as: UTF8.self)
                }
                func hasGraph(_ html: String) -> Bool {
                    html.contains("<script type=\"application/ld+json\">")
                        && html.contains("{\"@context\":\"https://schema.org\",\"@graph\":[")
                }
                try Expect.true(hasGraph(try Expect.notNil(try text("index.html"), "build.home")), "build.home.ld")
                let home = try Expect.notNil(try text("index.html"), "build.home")
                let charset = try Expect.notNil(home.range(of: "<meta charset"), "build.home.charset")
                try Expect.true(home.distance(from: home.startIndex, to: charset.lowerBound) < 1024, "build.head.charset-first")
                let headEnd = try Expect.notNil(home.range(of: "</head>"), "build.home.head-end")
                let ld = try Expect.notNil(home.range(of: "application/ld+json"), "build.home.ld-position")
                try Expect.true(home[ld.upperBound..<headEnd.lowerBound].contains("</script>") && !home[ld.upperBound..<headEnd.lowerBound].contains("<meta"), "build.head.ld-last")
                try Expect.true(hasGraph(try Expect.notNil(try text("contact.html"), "build.contact")), "build.contact.ld")
                try Expect.true(!(try Expect.notNil(try text("other/index.html"), "build.other").contains("ld+json")), "build.other.no-ld")

                let facts = try Expect.notNil(try text("facts.json"), "build.facts")
                try Expect.true(facts.hasPrefix("{\n  \"site\": \"https://profiled.example/\""), "build.facts.site")

                let llms = try Expect.notNil(try text("llms.txt"), "build.llms")
                try Expect.true(
                    llms.hasPrefix(
                        """
                        # Profiled

                        > A site with a profile

                        ## About Example Studio

                        - Founded: 2023-05
                        - Address: Main Street 1, 1000 AA Sampletown
                        """
                    ),
                    "build.llms.about-first"
                )
                try Expect.true(llms.contains("## Services\n\n- [Consult](https://profiled.example/consult/): One session to look at the situation.\n"), "build.llms.services")
                try Expect.true(!llms.contains("TAX") && !llms.contains("Secret"), "build.llms.hidden")
                try Expect.true(llms.contains("## How we work\n\n- Open: We explain every step.\n"), "build.llms.approach")
            }
        }
}
