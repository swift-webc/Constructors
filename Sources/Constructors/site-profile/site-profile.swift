import Foundation
import Primitives
import StructuredData

public extension Site {
    /// The organization behind a site, declared once: identity, people,
    /// services, a timeline and single claims. Every value says where it
    /// comes from (`Source`), when someone last checked it (`verified`), and
    /// where it may appear (`Visibility`). Pages, JSON-LD, `facts.json` and
    /// `llms.txt` are projections of it; none of them is written by hand.
    struct Profile:
        Sendable,
        Equatable
    {
        public var identity: Identity
        public var people: [Person]
        public var services: [Service]
        public var timeline: [Event]
        public var claims: [Claim]
        /// Statements and headings in the projections (`facts.json`, `llms.txt`).
        public var labels: Labels
        /// A value not verified for longer than this is stale (`stale(on:)`).
        public var reviewAge: Int

        public init(
            identity: Identity,
            people: [Person] = [],
            services: [Service] = [],
            timeline: [Event] = [],
            claims: [Claim] = [],
            labels: Labels = .english,
            reviewAgeDays: Int = 183
        ) {
            self.identity = identity
            self.people = people
            self.services = services
            self.timeline = timeline
            self.claims = claims
            self.labels = labels
            self.reviewAge = reviewAgeDays
        }
    }
}

// MARK: - Provenance

public extension Site.Profile {
    /// Where a value comes from.
    enum Source:
        Sendable,
        Hashable
    {
        /// A public page or register entry.
        case url(URL)
        /// An internal document (name or path), not published.
        case document(String)
        /// Stated by a named person of the organization.
        case owner(String)

        /// The citation in `facts.json`: the URL, or a description.
        public var citation: String {
            switch self {
            case .url(let url):
                return url.absoluteString
            case .document(let name):
                return "document: \(name)"
            case .owner(let name):
                return "stated by \(name)"
            }
        }
    }

    /// A place a value can be projected into: a page section, a file, a
    /// feed. Open-ended: a site names its own (`"newsletter"`) beside the
    /// standard ones, and a projection reads only what lists it.
    struct Target:
        RawRepresentable,
        Sendable,
        Hashable,
        ExpressibleByStringLiteral,
        CustomStringConvertible
    {
        public let rawValue: String

        public init(
            rawValue: String
        ) {
            self.rawValue = rawValue
        }

        public init(
            stringLiteral value: String
        ) {
            self.rawValue = value
        }

        public var description: String {
            rawValue
        }

        /// Pages that render the profile (about page, service cards, footer).
        public static let page: Target = "page"
        /// JSON-LD in the document head.
        public static let structuredData: Target = "structured-data"
        /// `facts.json`.
        public static let facts: Target = "facts"
        /// `llms.txt`.
        public static let llms: Target = "llms"
        /// The history timeline (events).
        public static let timeline: Target = "timeline"
        /// The news listing (events); opt-in, never part of `.everywhere`.
        public static let news: Target = "news"
    }

    /// The targets a value may appear in. `.everywhere` is the standard
    /// public set (page, structured data, facts, llms, timeline); news and
    /// site-named targets are always listed explicitly; `.none` keeps
    /// internal data next to public data without publishing it.
    struct Visibility:
        Sendable,
        Hashable,
        ExpressibleByArrayLiteral
    {
        public var targets: Set<Target>

        public init(
            _ targets: Set<Target>
        ) {
            self.targets = targets
        }

        public init(
            arrayLiteral elements: Target...
        ) {
            self.targets = Set(elements)
        }

        public func contains(
            _ target: Target
        ) -> Bool {
            targets.contains(target)
        }

        /// This visibility plus `extra`: `.everywhere.adding(.news)`.
        public func adding(
            _ extra: Target...
        ) -> Visibility {
            Visibility(targets.union(extra))
        }

        /// This visibility without `removed`: `.everywhere.removing(.timeline)`.
        public func removing(
            _ removed: Target...
        ) -> Visibility {
            Visibility(targets.subtracting(removed))
        }

        public static let everywhere: Visibility = [.page, .structuredData, .facts, .llms, .timeline]
        public static let none: Visibility = []
    }

    /// Source, last check and visibility of one declared value.
    struct Provenance:
        Sendable,
        Hashable
    {
        public var source: Source
        public var verified: Day
        public var visibility: Visibility

        public init(
            _ source: Source,
            verified: Day,
            visibility: Visibility = .everywhere
        ) {
            self.source = source
            self.verified = verified
            self.visibility = visibility
        }
    }

    /// One value with its provenance.
    struct Sourced<Value>:
        Sendable,
        Equatable
    where Value: Sendable & Equatable {
        public var value: Value
        public var provenance: Provenance

        public init(
            _ value: Value,
            _ source: Source,
            verified: Day,
            visibility: Visibility = .everywhere
        ) {
            self.value = value
            self.provenance = Provenance(source, verified: verified, visibility: visibility)
        }

        public func visible(
            in target: Target
        ) -> Value? {
            provenance.visibility.contains(target) ? value : nil
        }
    }
}

// MARK: - Dates

public extension Site.Profile {
    /// A calendar date as precise as it is known: `2023`, `2023-11` or
    /// `2023-11-01`. Literals in a declaration are checked by the type: an
    /// invalid one stops the build process at the first use (and the
    /// profile tests).
    struct Day:
        Invariant,
        Sendable,
        Hashable,
        Comparable,
        CustomStringConvertible,
        ExpressibleByStringLiteral
    {
        public enum Precision:
            Sendable,
            Hashable
        {
            case year
            case month
            case day
        }

        public enum Error:
            Swift.Error,
            Equatable
        {
            case malformed(String)
        }

        public let year: Int
        public let month: Int?
        public let day: Int?

        public init(
            _ raw: String
        ) throws(Error) {
            let parts = raw.split(separator: "-", omittingEmptySubsequences: false).map { Int($0) }
            guard (1...3).contains(parts.count),
                  parts.allSatisfy({ $0 != nil }),
                  let year = parts[0], (1000...9999).contains(year)
            else {
                throw .malformed(raw)
            }
            let month = parts.count > 1 ? parts[1] : nil
            let day = parts.count > 2 ? parts[2] : nil
            if let month, !(1...12).contains(month) {
                throw .malformed(raw)
            }
            if let day, let month {
                var components = DateComponents()
                components.year = year
                components.month = month
                components.day = day
                guard Self.calendar.date(from: components).map({ Self.calendar.component(.day, from: $0) }) == day else {
                    throw .malformed(raw)
                }
            }
            self.year = year
            self.month = month
            self.day = day
        }

        public init(
            stringLiteral value: String
        ) {
            do {
                try self.init(value)
            } catch {
                preconditionFailure("Site.Profile.Day: \(error) in literal \"\(value)\"")
            }
        }

        /// Today in UTC.
        public static func today(
            _ now: Date = Date()
        ) -> Day {
            let parts = calendar.dateComponents([.year, .month, .day], from: now)
            return Day(year: parts.year ?? 1970, month: parts.month, day: parts.day)
        }

        init(
            year: Int,
            month: Int?,
            day: Int?
        ) {
            self.year = year
            self.month = month
            self.day = day
        }

        public var precision: Precision {
            day != nil ? .day : month != nil ? .month : .year
        }

        /// ISO 8601 at the known precision.
        public var description: String {
            var out = String(format: "%04d", year)
            if let month {
                out += String(format: "-%02d", month)
            }
            if let day {
                out += String(format: "-%02d", day)
            }
            return out
        }

        /// The first moment the date can mean (missing parts as 1).
        public var start: Date {
            var components = DateComponents()
            components.year = year
            components.month = month ?? 1
            components.day = day ?? 1
            return Self.calendar.date(from: components) ?? Date(timeIntervalSince1970: 0)
        }

        public static func < (
            lhs: Day,
            rhs: Day
        ) -> Bool {
            (lhs.year, lhs.month ?? 0, lhs.day ?? 0) < (rhs.year, rhs.month ?? 0, rhs.day ?? 0)
        }

        static let calendar: Calendar = {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
            return calendar
        }()
    }
}

// MARK: - Parts

public extension Site.Profile {
    struct Address:
        Sendable,
        Hashable
    {
        public var street: String
        public var postalCode: String
        public var locality: String
        /// ISO 3166 alpha-2.
        public var country: String

        public init(
            street: String,
            postalCode: String,
            locality: String,
            country: String
        ) {
            self.street = street
            self.postalCode = postalCode
            self.locality = locality
            self.country = country
        }

        public var line: String {
            "\(street), \(postalCode) \(locality)"
        }
    }

    /// A point on the map (WGS84): `geo`.
    struct Coordinates:
        Sendable,
        Hashable
    {
        public var latitude: Double
        public var longitude: Double

        public init(
            latitude: Double,
            longitude: Double
        ) {
            self.latitude = latitude
            self.longitude = longitude
        }

        public var line: String {
            "\(latitude), \(longitude)"
        }
    }

    /// Opening hours on some days, `opens` and `closes` as `HH:MM`, as the
    /// Business Profile lists them.
    struct Hours:
        Sendable,
        Hashable
    {
        public var days: [DayOfWeek]
        public var opens: String
        public var closes: String

        public init(
            days: [DayOfWeek],
            opens: String,
            closes: String
        ) {
            self.days = days
            self.opens = opens
            self.closes = closes
        }

        public static func daily(
            opens: String,
            closes: String
        ) -> Hours {
            Hours(days: DayOfWeek.allCases, opens: opens, closes: closes)
        }

        /// `Elke dag 9:00 – 21:00`, `maandag, dinsdag 9:00 – 17:00`.
        public func text(
            _ labels: Labels
        ) -> String {
            let days = Set(self.days) == Set(DayOfWeek.allCases)
                ? labels.everyDay
                : self.days.map { labels.weekdays[$0] ?? $0.rawValue }.joined(separator: ", ")
            return "\(days) \(Self.clock(opens)) – \(Self.clock(closes))"
        }

        /// `09:00` → `9:00`.
        static func clock(
            _ time: String
        ) -> String {
            time.hasPrefix("0") && time.count == 5 ? String(time.dropFirst()) : time
        }
    }

    /// A registry number: `KvK`, `VAT`.
    struct Identifier:
        Sendable,
        Hashable
    {
        public var name: String
        public var value: String

        public init(
            _ name: String,
            _ value: String
        ) {
            self.name = name
            self.value = value
        }
    }

    struct Identity:
        Sendable,
        Equatable
    {
        public var name: Sourced<String>
        public var legalName: Sourced<String>?
        /// schema.org types, most specific last: `["LocalBusiness", "ProfessionalService"]`.
        public var types: [String]
        public var description: Sourced<String>?
        /// Absolute URL or a root path on the site (`/assets/…`).
        public var logo: String?
        public var email: Sourced<String>?
        public var telephone: Sourced<String>?
        public var address: Sourced<Address>?
        public var identifiers: [Sourced<Identifier>]
        public var founded: Sourced<Day>?
        public var areaServed: Sourced<[String]>?
        public var languages: Sourced<[String]>?
        /// The organization's own profiles elsewhere (`sameAs`).
        public var profiles: Sourced<[URL]>?
        /// The place on a map (a Google Maps `cid` URL): `hasMap`.
        public var map: Sourced<URL>?
        /// The address's point on the map: `geo`.
        public var geo: Sourced<Coordinates>?
        public var hours: Sourced<[Hours]>?
        public var topics: Sourced<[String]>?

        public init(
            name: Sourced<String>,
            legalName: Sourced<String>? = nil,
            types: [String] = ["Organization"],
            description: Sourced<String>? = nil,
            logo: String? = nil,
            email: Sourced<String>? = nil,
            telephone: Sourced<String>? = nil,
            address: Sourced<Address>? = nil,
            identifiers: [Sourced<Identifier>] = [],
            founded: Sourced<Day>? = nil,
            areaServed: Sourced<[String]>? = nil,
            languages: Sourced<[String]>? = nil,
            profiles: Sourced<[URL]>? = nil,
            map: Sourced<URL>? = nil,
            geo: Sourced<Coordinates>? = nil,
            hours: Sourced<[Hours]>? = nil,
            topics: Sourced<[String]>? = nil
        ) {
            self.name = name
            self.legalName = legalName
            self.types = types
            self.description = description
            self.logo = logo
            self.email = email
            self.telephone = telephone
            self.address = address
            self.identifiers = identifiers
            self.founded = founded
            self.areaServed = areaServed
            self.languages = languages
            self.profiles = profiles
            self.map = map
            self.geo = geo
            self.hours = hours
            self.topics = topics
        }
    }

    /// Another organization a person belongs to, by its name and site.
    struct Affiliation:
        Sendable,
        Equatable
    {
        public var name: String
        public var site: URL

        public init(
            name: String,
            site: URL
        ) {
            self.name = name
            self.site = site
        }
    }

    struct Person:
        Sendable,
        Equatable
    {
        /// Stable key (`casper`), also the JSON-LD node id.
        public var id: String
        public var name: String
        public var role: String
        public var founder: Bool
        public var bio: String?
        /// A portrait: absolute URL or a root path on the site (`/assets/…`).
        public var image: String?
        /// Professional profiles (`sameAs`).
        public var profiles: [URL]
        /// Organizations of their own site the person belongs to.
        public var affiliations: [Affiliation]
        public var provenance: Provenance

        public init(
            id: String,
            name: String,
            role: String,
            founder: Bool = false,
            bio: String? = nil,
            image: String? = nil,
            profiles: [URL] = [],
            affiliations: [Affiliation] = [],
            _ provenance: Provenance
        ) {
            self.affiliations = affiliations
            self.id = id
            self.name = name
            self.role = role
            self.founder = founder
            self.bio = bio
            self.image = image
            self.profiles = profiles
            self.provenance = provenance
        }
    }

    struct Service:
        Sendable,
        Equatable
    {
        public enum Format:
            String,
            Sendable,
            Hashable
        {
            case atHome = "at-home"
            case onLocation = "on-location"
            case online
        }

        /// A problem-specific offer within a service (reactivity within
        /// behaviour therapy), with its own page when it has one.
        public struct Focus:
            Sendable,
            Equatable
        {
            public var id: String
            public var name: String
            public var summary: String?
            public var page: Site.Page?
            /// What it costs, when public: the page shows these and the
            /// structured data carries them.
            public var offers: [Offer]

            public init(
                id: String,
                name: String,
                summary: String? = nil,
                page: Site.Page? = nil,
                offers: [Offer] = []
            ) {
                self.id = id
                self.name = name
                self.summary = summary
                self.page = page
                self.offers = offers
            }
        }

        /// A priced form of a service or focus (`Hybride`, € 525 per
        /// module): one value for the page, the structured data and
        /// `facts.json`.
        public struct Offer:
            Sendable,
            Equatable
        {
            public var id: String
            public var name: String
            public var price: Decimal
            public var currency: String
            /// What the price is for (`per module`).
            public var unit: String?
            public var summary: String?

            public init(
                id: String,
                name: String,
                price: Decimal,
                currency: String = "EUR",
                unit: String? = nil,
                summary: String? = nil
            ) {
                self.id = id
                self.name = name
                self.price = price
                self.currency = currency
                self.unit = unit
                self.summary = summary
            }
        }

        public var id: String
        public var name: String
        public var summary: String
        /// One short line for compact listings (tiles, menus); the summary
        /// where none is given.
        public var short: String?
        public var audience: String?
        public var formats: [Format]
        /// The price model in words when public (`Prijs op aanvraag`).
        public var price: String?
        public var page: Site.Page?
        public var focus: [Focus]
        public var provenance: Provenance

        public init(
            id: String,
            name: String,
            summary: String,
            short: String? = nil,
            audience: String? = nil,
            formats: [Format] = [],
            price: String? = nil,
            page: Site.Page? = nil,
            focus: [Focus] = [],
            _ provenance: Provenance
        ) {
            self.id = id
            self.name = name
            self.summary = summary
            self.short = short
            self.audience = audience
            self.formats = formats
            self.price = price
            self.page = page
            self.focus = focus
            self.provenance = provenance
        }
    }

    struct Event:
        Sendable,
        Equatable
    {
        public enum Kind:
            String,
            Sendable,
            Hashable,
            CaseIterable
        {
            case founding
            case milestone
            case service
            case publication
            case press
            case partnership
            case education
            /// A versioned release (`releaseEvents`).
            case release
            case other
        }

        public var id: String
        public var date: Day
        public var kind: Kind
        public var title: String
        public var text: String?
        public var links: [URL]
        public var provenance: Provenance

        public init(
            id: String,
            date: Day,
            kind: Kind,
            title: String,
            text: String? = nil,
            links: [URL] = [],
            _ provenance: Provenance
        ) {
            self.id = id
            self.date = date
            self.kind = kind
            self.title = title
            self.text = text
            self.links = links
            self.provenance = provenance
        }
    }

    struct Claim:
        Sendable,
        Equatable
    {
        public var id: String
        /// A short heading when the claim is shown as a block ("Een prijs
        /// voor een doel"); part of its `facts.json` statement.
        public var title: String?
        public var statement: String
        public var provenance: Provenance

        public init(
            id: String,
            title: String? = nil,
            statement: String,
            _ provenance: Provenance
        ) {
            self.id = id
            self.title = title
            self.statement = statement
            self.provenance = provenance
        }
    }

    /// The words the projections use, per language.
    struct Labels:
        Sendable,
        Equatable
    {
        public var name: String
        public var legalName: String
        public var description: String
        public var email: String
        public var telephone: String
        public var address: String
        public var founded: String
        public var areaServed: String
        public var languages: String
        public var profiles: String
        public var map: String
        public var geo: String
        public var hours: String
        public var everyDay: String
        public var weekdays: [DayOfWeek: String]
        public var priceRange: String
        public var topics: String
        public var service: String
        public var services: String
        public var about: String
        /// The heading for titled claims in `llms.txt` (how the organization works).
        public var approach: String
        public var formats: [Service.Format: String]

        public init(
            name: String,
            legalName: String,
            description: String,
            email: String,
            telephone: String,
            address: String,
            founded: String,
            areaServed: String,
            languages: String,
            profiles: String,
            map: String,
            geo: String,
            hours: String,
            everyDay: String,
            weekdays: [DayOfWeek: String],
            priceRange: String,
            topics: String,
            service: String,
            services: String,
            about: String,
            approach: String,
            formats: [Service.Format: String]
        ) {
            self.name = name
            self.legalName = legalName
            self.description = description
            self.email = email
            self.telephone = telephone
            self.address = address
            self.founded = founded
            self.areaServed = areaServed
            self.languages = languages
            self.profiles = profiles
            self.map = map
            self.geo = geo
            self.hours = hours
            self.everyDay = everyDay
            self.weekdays = weekdays
            self.priceRange = priceRange
            self.topics = topics
            self.service = service
            self.services = services
            self.about = about
            self.approach = approach
            self.formats = formats
        }

        public static let english = Labels(
            name: "Name",
            legalName: "Legal name",
            description: "Description",
            email: "Email",
            telephone: "Telephone",
            address: "Address",
            founded: "Founded",
            areaServed: "Area served",
            languages: "Languages",
            profiles: "Profiles",
            map: "Map",
            geo: "Coordinates",
            hours: "Opening hours",
            everyDay: "Every day",
            weekdays: [.monday: "Monday", .tuesday: "Tuesday", .wednesday: "Wednesday", .thursday: "Thursday", .friday: "Friday", .saturday: "Saturday", .sunday: "Sunday"],
            priceRange: "Price range",
            topics: "Topics",
            service: "Service",
            services: "Services",
            about: "About",
            approach: "How we work",
            formats: [.atHome: "at home", .onLocation: "on location", .online: "online"]
        )

        public static let dutch = Labels(
            name: "Naam",
            legalName: "Statutaire naam",
            description: "Omschrijving",
            email: "E-mail",
            telephone: "Telefoon",
            address: "Adres",
            founded: "Opgericht",
            areaServed: "Werkgebied",
            languages: "Talen",
            profiles: "Profielen",
            map: "Kaart",
            geo: "Coördinaten",
            hours: "Openingstijden",
            everyDay: "Elke dag",
            weekdays: [.monday: "maandag", .tuesday: "dinsdag", .wednesday: "woensdag", .thursday: "donderdag", .friday: "vrijdag", .saturday: "zaterdag", .sunday: "zondag"],
            priceRange: "Prijsindicatie",
            topics: "Onderwerpen",
            service: "Dienst",
            services: "Diensten",
            about: "Over",
            approach: "Werkwijze",
            formats: [.atHome: "aan huis", .onLocation: "op locatie", .online: "online"]
        )
    }
}

// MARK: - Declaration

public extension Site.Declaring {
    static var profile: Site.Profile? {
        nil
    }
}
