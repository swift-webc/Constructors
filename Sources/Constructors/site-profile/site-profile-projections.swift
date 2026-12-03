import Foundation

// MARK: - JSON with a fixed key order

public extension Site.Profile {
    /// JSON whose objects keep declaration order, so projections are
    /// byte-for-byte stable across builds (content addressing, caches).
    indirect enum JSON:
        Sendable,
        Equatable
    {
        case string(String)
        case number(Int)
        case bool(Bool)
        case array([JSON])
        case object([(String, JSON)])
        case null

        public static func == (
            lhs: JSON,
            rhs: JSON
        ) -> Bool {
            lhs.rendered() == rhs.rendered()
        }

        /// Pretty with two-space indents, or compact.
        public func rendered(
            pretty: Bool = true
        ) -> String {
            var out = ""
            write(into: &out, indent: pretty ? 0 : nil)
            return out
        }

        private func write(
            into out: inout String,
            indent: Int?
        ) {
            func newline(_ level: Int) {
                guard indent != nil else { return }
                out += "\n" + String(repeating: "  ", count: level)
            }
            let level = indent ?? 0
            let separator = indent == nil ? ":" : ": "

            switch self {
            case .string(let value):
                out += Self.quoted(value)
            case .number(let value):
                out += String(value)
            case .bool(let value):
                out += value ? "true" : "false"
            case .null:
                out += "null"
            case .array(let items):
                guard !items.isEmpty else {
                    out += "[]"
                    return
                }
                out += "["
                for (index, item) in items.enumerated() {
                    if index > 0 { out += "," }
                    newline(level + 1)
                    item.write(into: &out, indent: indent.map { _ in level + 1 })
                }
                newline(level)
                out += "]"
            case .object(let members):
                guard !members.isEmpty else {
                    out += "{}"
                    return
                }
                out += "{"
                for (index, member) in members.enumerated() {
                    if index > 0 { out += "," }
                    newline(level + 1)
                    out += Self.quoted(member.0) + separator
                    member.1.write(into: &out, indent: indent.map { _ in level + 1 })
                }
                newline(level)
                out += "}"
            }
        }

        static func quoted(
            _ text: String
        ) -> String {
            var out = "\""
            for scalar in text.unicodeScalars {
                switch scalar {
                case "\"": out += "\\\""
                case "\\": out += "\\\\"
                case "\n": out += "\\n"
                case "\r": out += "\\r"
                case "\t": out += "\\t"
                // `</script>` can't end an inline JSON-LD block
                case "<": out += "\\u003c"
                default:
                    if scalar.value < 0x20 {
                        out += String(format: "\\u%04x", scalar.value)
                    } else {
                        out.unicodeScalars.append(scalar)
                    }
                }
            }
            return out + "\""
        }
    }
}

/// Builds an object, dropping members whose value is nil.
private func object(
    _ members: [(String, Site.Profile.JSON?)]
) -> Site.Profile.JSON {
    .object(members.compactMap { key, value in value.map { (key, $0) } })
}

private func strings(
    _ values: [String]?
) -> Site.Profile.JSON? {
    guard let values, !values.isEmpty else { return nil }
    return .array(values.map { .string($0) })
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
        let json = object([
            ("site", .string(site)),
            ("organization", .string(identity.name.value)),
            ("statements", .array(visible.map { statement in
                object([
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

// MARK: - JSON-LD

public extension Site.Profile {
    /// The schema.org graph: the organization, its people (founders linked),
    /// and its services as an offer catalog. Only values visible in
    /// `.structuredData`. `base` is the site's canonical base.
    func structuredData(
        base: URL
    ) -> JSON {
        let root = base.absoluteString.hasSuffix("/") ? String(base.absoluteString.dropLast()) : base.absoluteString
        let organizationID = root + "/#organization"
        let scope: Target = .structuredData

        func absolute(_ pathOrURL: String) -> String {
            pathOrURL.hasPrefix("/") ? root + pathOrURL : pathOrURL
        }

        func personID(_ person: Person) -> String {
            root + "/#person-" + person.id
        }

        let visiblePeople = people.filter { $0.provenance.visibility.contains(scope) }
        let visibleServices = services.filter { $0.provenance.visibility.contains(scope) }

        let address = identity.address?.visible(in: scope).map { address in
            object([
                ("@type", .string("PostalAddress")),
                ("streetAddress", .string(address.street)),
                ("postalCode", .string(address.postalCode)),
                ("addressLocality", .string(address.locality)),
                ("addressCountry", .string(address.country)),
            ])
        }

        let identifiers = identity.identifiers.compactMap { $0.visible(in: scope) }.map { identifier in
            object([
                ("@type", .string("PropertyValue")),
                ("propertyID", .string(identifier.name)),
                ("value", .string(identifier.value)),
            ])
        }

        let founders = visiblePeople.filter(\.founder).map { JSON.object([("@id", .string(personID($0)))]) }

        let offers = visibleServices.map { service in
            JSON.object([
                ("@type", .string("Offer")),
                ("itemOffered", object([
                    ("@type", .string("Service")),
                    ("name", .string(service.name)),
                    ("description", .string(service.summary)),
                    ("url", service.page.map { .string(root + $0.href) }),
                    ("provider", .object([("@id", .string(organizationID))])),
                ])),
            ])
        }

        let types: JSON = identity.types.count == 1 ? .string(identity.types[0]) : .array(identity.types.map { .string($0) })

        let organization = object([
            ("@type", types),
            ("@id", .string(organizationID)),
            ("name", .string(identity.name.value)),
            ("legalName", identity.legalName?.visible(in: scope).map { .string($0) }),
            ("url", .string(root + "/")),
            ("logo", identity.logo.map { .string(absolute($0)) }),
            ("description", identity.description?.visible(in: scope).map { .string($0) }),
            ("email", identity.email?.visible(in: scope).map { .string($0) }),
            ("telephone", identity.telephone?.visible(in: scope).map { .string($0) }),
            ("address", address),
            ("foundingDate", identity.founded?.visible(in: scope).map { .string($0.description) }),
            ("areaServed", strings(identity.areaServed?.visible(in: scope))),
            ("availableLanguage", strings(identity.languages?.visible(in: scope))),
            ("knowsAbout", strings(identity.topics?.visible(in: scope))),
            ("identifier", identifiers.isEmpty ? nil : .array(identifiers)),
            ("founder", founders.isEmpty ? nil : .array(founders)),
            ("sameAs", strings(identity.profiles?.visible(in: scope)?.map(\.absoluteString))),
            ("hasMap", identity.map?.visible(in: scope).map { .string($0.absoluteString) }),
            ("hasOfferCatalog", offers.isEmpty ? nil : .object([
                ("@type", .string("OfferCatalog")),
                ("name", .string(labels.services)),
                ("itemListElement", .array(offers)),
            ])),
        ])

        let persons = visiblePeople.map { person in
            object([
                ("@type", .string("Person")),
                ("@id", .string(personID(person))),
                ("name", .string(person.name)),
                ("jobTitle", .string(person.role)),
                ("description", person.bio.map { .string($0) }),
                ("image", person.image.map { .string(absolute($0)) }),
                ("worksFor", .object([("@id", .string(organizationID))])),
                ("sameAs", strings(person.profiles.map(\.absoluteString))),
            ])
        }

        return .object([
            ("@context", .string("https://schema.org")),
            ("@graph", .array([organization] + persons)),
        ])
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
