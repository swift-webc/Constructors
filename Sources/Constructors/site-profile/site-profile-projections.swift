import Foundation
import StructuredData

// MARK: - JSON-LD

public extension Site.Profile {
    /// The `@id` of the organization on `base` (`https://…/#organization`):
    /// other entities refer to it instead of repeating it.
    static func organizationID(
        base: URL
    ) -> String {
        let root = base.absoluteString.hasSuffix("/") ? String(base.absoluteString.dropLast()) : base.absoluteString
        return root + "/#organization"
    }

    /// The schema.org graph: the organization, its people (founders linked),
    /// and its services as an offer catalog. Only values visible in
    /// `.structuredData`. `base` is the site's canonical base.
    func structuredData(
        base: URL
    ) -> Graph {
        let root = base.absoluteString.hasSuffix("/") ? String(base.absoluteString.dropLast()) : base.absoluteString
        let organization = Reference(Self.organizationID(base: base))
        let scope: Target = .structuredData

        func personID(_ person: Person) -> String {
            root + "/#person-" + person.id
        }

        let visiblePeople = people.filter { $0.provenance.visibility.contains(scope) }
        let visibleServices = services.filter { $0.provenance.visibility.contains(scope) }

        let address = identity.address?.visible(in: scope).map { address in
            PostalAddress(
                streetAddress: address.street,
                postalCode: address.postalCode,
                addressLocality: address.locality,
                addressCountry: address.country
            )
        }

        let catalog = visibleServices.map { service in
            StructuredData.Offer(
                itemOffered: StructuredData.Service(
                    name: service.name,
                    description: service.summary,
                    url: service.page.map { root + $0.href },
                    provider: organization
                )
            )
        }

        let node = Organization(
            types: identity.types,
            id: organization.id,
            name: identity.name.value,
            url: root + "/",
            legalName: identity.legalName?.visible(in: scope),
            logo: identity.logo.map { absolute($0, base: root) },
            description: identity.description?.visible(in: scope),
            email: identity.email?.visible(in: scope),
            telephone: identity.telephone?.visible(in: scope),
            address: address,
            foundingDate: identity.founded?.visible(in: scope).map(\.description),
            areaServed: identity.areaServed?.visible(in: scope) ?? [],
            availableLanguage: identity.languages?.visible(in: scope) ?? [],
            knowsAbout: identity.topics?.visible(in: scope) ?? [],
            identifiers: identity.identifiers.compactMap { $0.visible(in: scope) }.map { PropertyValue(propertyID: $0.name, value: $0.value) },
            founders: visiblePeople.filter(\.founder).map { Reference(personID($0)) },
            sameAs: identity.profiles?.visible(in: scope)?.map(\.absoluteString) ?? [],
            hasMap: identity.map?.visible(in: scope)?.absoluteString,
            geo: identity.geo?.visible(in: scope).map { GeoCoordinates(latitude: $0.latitude, longitude: $0.longitude) },
            openingHours: (identity.hours?.visible(in: scope) ?? []).map { OpeningHoursSpecification(days: $0.days, opens: $0.opens, closes: $0.closes) },
            priceRange: priceRange(in: scope),
            offerCatalog: catalog.isEmpty ? nil : OfferCatalog(name: labels.services, offers: catalog)
        )

        let persons: [any SchemaNode] = visiblePeople.map { person in
            StructuredData.Person(
                id: personID(person),
                name: person.name,
                jobTitle: person.role,
                description: person.bio,
                image: person.image.map { absolute($0, base: root) },
                worksFor: organization,
                affiliation: person.affiliations.map {
                    Organization(
                        id: Self.organizationID(base: $0.site),
                        name: $0.name,
                        url: $0.site.absoluteString
                    )
                },
                sameAs: person.profiles.map(\.absoluteString)
            )
        }

        return Graph([node] + persons)
    }

    /// The service a page is about (a service's own page, or a focus area's),
    /// with its offers: a `Service` entity provided by the organization.
    func service(
        on page: Site.Page,
        base: URL
    ) -> StructuredData.Service? {
        let root = base.absoluteString.hasSuffix("/") ? String(base.absoluteString.dropLast()) : base.absoluteString
        let provider = Reference(Self.organizationID(base: base))
        let areas = identity.areaServed?.visible(in: .structuredData) ?? []
        func offers(_ offers: [Service.Offer]) -> [StructuredData.Offer] {
            offers.map { offer in
                StructuredData.Offer(
                    name: offer.name,
                    description: [offer.unit, offer.summary].compactMap { $0 }.joined(separator: ": ").nilIfEmpty,
                    price: offer.price,
                    priceCurrency: offer.currency,
                    url: root + page.href
                )
            }
        }
        for service in services where service.provenance.visibility.contains(.structuredData) {
            if service.page == page {
                return .init(name: service.name, description: service.summary, url: root + page.href, provider: provider, areaServed: areas)
            }
            if let focus = service.focus.first(where: { $0.page == page }) {
                return .init(
                    name: focus.name,
                    description: focus.summary ?? service.summary,
                    url: root + page.href,
                    provider: provider,
                    serviceType: service.name,
                    areaServed: areas,
                    offers: offers(focus.offers)
                )
            }
        }
        return nil
    }

    /// The span of the offers visible in `scope` (`€450-€600`, one price
    /// alone as `€450`), so the price indication can't drift from the
    /// prices; nil without offers or with more than one currency.
    func priceRange(
        in scope: Target
    ) -> String? {
        let offers = services
            .filter { $0.provenance.visibility.contains(scope) }
            .flatMap { $0.focus.flatMap(\.offers) }
        guard let low = offers.map(\.price).min(),
              let high = offers.map(\.price).max(),
              Set(offers.map(\.currency)).count == 1,
              let currency = offers.first?.currency else { return nil }
        let symbol = currency == "EUR" ? "€" : currency + " "
        func amount(_ value: Decimal) -> String {
            symbol + NSDecimalNumber(decimal: value).stringValue
        }
        return low == high ? amount(low) : amount(low) + "-" + amount(high)
    }
}

private extension String {
    var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}

// MARK: - Statements (facts.json)

public extension Site.Profile {
    /// One public statement with its provenance: the unit of `facts.json`.
    struct Statement:
        Sendable,
        Hashable
    {
        public var id: String
        public var statement: String
        public var provenance: Provenance
    }

    /// Every declared statement, visible or not, in a fixed order: identity,
    /// people, services, timeline (chronological), claims.
    var statements: [Statement] {
        var out: [Statement] = []
        let labels = self.labels

        func add<Value>(
            _ id: String,
            _ sourced: Sourced<Value>?,
            _ text: (Value) -> String
        ) {
            guard let sourced else { return }
            out.append(Statement(id: id, statement: text(sourced.value), provenance: sourced.provenance))
        }

        let identity = self.identity
        add("identity.name", identity.name) { "\(labels.name): \($0)" }
        add("identity.legal-name", identity.legalName) { "\(labels.legalName): \($0)" }
        add("identity.description", identity.description) { "\(labels.description): \($0)" }
        add("identity.founded", identity.founded) { "\(labels.founded): \($0)" }
        add("identity.address", identity.address) { "\(labels.address): \($0.line)" }
        add("identity.telephone", identity.telephone) { "\(labels.telephone): \($0)" }
        add("identity.email", identity.email) { "\(labels.email): \($0)" }
        for identifier in identity.identifiers {
            add("identity.identifier.\(identifier.value.name.lowercased())", identifier) { "\($0.name): \($0.value)" }
        }
        add("identity.area-served", identity.areaServed) { "\(labels.areaServed): \($0.joined(separator: ", "))" }
        add("identity.languages", identity.languages) { "\(labels.languages): \($0.joined(separator: ", "))" }
        add("identity.profiles", identity.profiles) { "\(labels.profiles): \($0.map(\.absoluteString).joined(separator: ", "))" }
        add("identity.map", identity.map) { "\(labels.map): \($0.absoluteString)" }
        add("identity.geo", identity.geo) { "\(labels.geo): \($0.line)" }
        add("identity.hours", identity.hours) { "\(labels.hours): \($0.map { $0.text(labels) }.joined(separator: "; "))" }
        add("identity.topics", identity.topics) { "\(labels.topics): \($0.joined(separator: ", "))" }

        for person in people {
            out.append(Statement(id: "person.\(person.id)", statement: "\(person.name): \(person.role)", provenance: person.provenance))
        }

        for service in services {
            var text = "\(labels.service): \(service.name). \(service.summary)"
            let formats = service.formats.compactMap { labels.formats[$0] }
            if !formats.isEmpty {
                text += " (\(formats.joined(separator: ", ")))"
            }
            if let price = service.price {
                text += " \(price)"
            }
            out.append(Statement(id: "service.\(service.id)", statement: text, provenance: service.provenance))
        }

        for event in timeline.sorted(by: { $0.date < $1.date }) {
            out.append(Statement(id: "event.\(event.id)", statement: "\(event.date): \(event.title)", provenance: event.provenance))
        }

        for claim in claims {
            let text = claim.title.map { "\($0): \(claim.statement)" } ?? claim.statement
            out.append(Statement(id: "claim.\(claim.id)", statement: text, provenance: claim.provenance))
        }

        return out
    }

    /// The events projected into `target`, newest first.
    func events(
        for target: Target
    ) -> [Event] {
        timeline
            .filter { $0.provenance.visibility.contains(target) }
            .sorted { $0.date > $1.date }
    }

    /// Statements whose last check is older than `reviewAge` on `day`.
    func stale(
        on day: Day = .today()
    ) -> [Statement] {
        let limit = day.start.addingTimeInterval(-Double(reviewAge) * 86_400)
        return statements.filter { $0.provenance.verified.start < limit }
    }

    /// `facts.json`: every statement visible in `.facts`, with source and
    /// date. Internal documents and owner statements are cited by kind;
    /// what they say is the statement itself.
    func factsJSON(
        site: String
    ) -> String {
        let visible = statements.filter { $0.provenance.visibility.contains(.facts) }
        let json = OrderedJSON.members([
            ("site", .string(site)),
            ("organization", .string(identity.name.value)),
            ("statements", .array(visible.map { statement in
                OrderedJSON.members([
                    ("id", .string(statement.id)),
                    ("statement", .string(statement.statement)),
                    ("source", .string(statement.provenance.source.citation)),
                    ("verified", .string(statement.provenance.verified.description)),
                ])
            })),
        ])
        return json.rendered() + "\n"
    }
}

// MARK: - llms.txt

public extension Site.Profile {
    /// The profile's part of `llms.txt`: an about list (identity) and the
    /// services, values visible in `.llms` only. `url` resolves service pages.
    func llmsSections(
        url: (Site.Page) -> String
    ) -> String {
        let scope: Target = .llms
        var about: [String] = []

        func line<Value>(_ label: String, _ sourced: Sourced<Value>?, _ text: (Value) -> String) {
            guard let value = sourced?.visible(in: scope) else { return }
            about.append("- \(label): \(text(value))")
        }

        line(labels.legalName, identity.legalName) { $0 }
        line(labels.founded, identity.founded) { $0.description }
        line(labels.address, identity.address) { $0.line }
        line(labels.areaServed, identity.areaServed) { $0.joined(separator: ", ") }
        line(labels.languages, identity.languages) { $0.joined(separator: ", ") }
        line(labels.telephone, identity.telephone) { $0 }
        line(labels.email, identity.email) { $0 }
        for identifier in identity.identifiers {
            line(identifier.value.name, identifier) { $0.value }
        }
        for person in people where person.provenance.visibility.contains(scope) {
            about.append("- \(person.name): \(person.role)")
        }
        line(labels.profiles, identity.profiles) { $0.map(\.absoluteString).joined(separator: ", ") }
        line(labels.map, identity.map) { $0.absoluteString }
        line(labels.hours, identity.hours) { $0.map { $0.text(labels) }.joined(separator: "; ") }

        var out = ""
        if !about.isEmpty {
            out += "\n## \(labels.about) \(identity.name.value)\n\n" + about.joined(separator: "\n") + "\n"
        }

        let services = self.services.filter { $0.provenance.visibility.contains(scope) }
        if !services.isEmpty {
            out += "\n## \(labels.services)\n\n"
            out += services.map { service in
                let name = service.page.map { "[\(service.name)](\(url($0)))" } ?? service.name
                return "- \(name): \(service.summary)"
            }.joined(separator: "\n") + "\n"
        }

        // titled claims: how the organization works
        let approach = claims.filter { $0.title != nil && $0.provenance.visibility.contains(scope) }
        if !approach.isEmpty {
            out += "\n## \(labels.approach)\n\n"
            out += approach.map { "- \($0.title ?? ""): \($0.statement)" }.joined(separator: "\n") + "\n"
        }

        return out
    }
}
