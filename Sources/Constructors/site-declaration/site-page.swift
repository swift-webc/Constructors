import DSL
import FileTypes
import Foundation
import Path
import Primitives

/// Declared sites: `@Site` types, their pages, and what links them.
public enum Site {}

public extension Site {
    /// A page of a declared site, as a value: what links, hover cards and the
    /// route table refer to. `@Page` generates these; they can be written by
    /// hand too.
    struct Page:
        Sendable,
        Hashable
    {
        /// The site's host (`hondenmeesters.nl`).
        public let host: String
        /// Route segments from the site root; empty for the root page.
        public let path: [String]
        public let title: String
        /// One line for hover cards, indexes and the meta description.
        public let summary: String?
        /// Who the page is for: `.internal` pages exist only in builds
        /// with internal content (local, test).
        public let audience: Audience
        /// Whether indexes list the page: `.unlisted` pages exist and are
        /// reachable but stay out of the sitemap and `llms.txt` and carry
        /// `noindex` (pages reached from emails, previews). `.linked` pages
        /// stay out of indexes too, but are public content: they keep their
        /// Markdown.
        public let listing: Listing
        /// The file type of a file page (`.text(.html)`: `/contact.html`,
        /// the form existing sites keep); nil for a directory page
        /// (`/contact/`).
        public let filetype: AnyFileType?
        /// What sort of page it is, for the checks that depend on it (the
        /// structured data it should carry, whether it may be short).
        public let kind: Kind?
        /// What the page should be found for, the primary term first: the
        /// term checks (title, h1, intro, one page per term) read them.
        public let terms: [String]
        /// When the page was published and last changed, where it is known:
        /// the sitemap's `lastmod` (`Site.Derivations.dates`).
        public let dates: Dates

        public init(
            host: String,
            path: [String],
            title: String,
            summary: String? = nil,
            audience: Audience = .everyone,
            listing: Listing = .listed,
            file filetype: AnyFileType? = nil,
            kind: Kind? = nil,
            terms: [String] = [],
            published: Site.Profile.Day? = nil,
            modified: Site.Profile.Day? = nil
        ) {
            self.host = host
            self.path = path
            self.title = title
            self.summary = summary
            self.audience = audience
            self.listing = listing
            self.filetype = filetype
            self.kind = kind
            self.terms = terms
            self.dates = Dates(published: published, modified: modified)
        }

        public init<Declared: Site.Declaring>(
            _ site: Declared.Type,
            path: [String],
            title: String,
            summary: String? = nil,
            audience: Audience = .everyone,
            listing: Listing = .listed,
            file filetype: AnyFileType? = nil,
            kind: Kind? = nil,
            terms: [String] = [],
            published: Site.Profile.Day? = nil,
            modified: Site.Profile.Day? = nil
        ) {
            self.init(
                host: Declared.host,
                path: path,
                title: title,
                summary: summary,
                audience: audience,
                listing: listing,
                file: filetype,
                kind: kind,
                terms: terms,
                published: published,
                modified: modified
            )
        }

        /// `aanbod.consult`; the root page is `index`.
        public var identifier: PageIdentifier {
            .init(rawValue: path.isEmpty ? "index" : path.joined(separator: "."))
        }

        /// The Markdown alternate, beside the page as llmstxt.org has it:
        /// `/aanbod/consult/index.html.md`, `/contact.html.md`.
        public var markdownHref: String {
            href.hasSuffix("/") ? href + "index.html.md" : href + ".md"
        }

        /// `/aanbod/consult/`, or `/contact.html` for a file page.
        public var href: String {
            guard !path.isEmpty else { return "/" }
            return "/" + path.joined(separator: "/") + (filetype?.component ?? "/")
        }

        /// Whether the page is a file (`/contact.html`) rather than a
        /// directory page (`/contact/`).
        public var isFile: Bool {
            filetype != nil
        }

        /// The key StructuredContent links carry: `<host>/<path>`, so a link
        /// resolves within its own site or across to another.
        public var pageKey: StructuredContent.PageKey {
            .init(rawValue: ([host] + path).joined(separator: "/"))
        }
    }

    /// Whether indexes (sitemap, `llms.txt`, search engines) list a page.
    enum Listing:
        String,
        Sendable,
        Hashable,
        Codable,
        CaseIterable
    {
        case listed
        /// Public content reached from the pages that cite it, too small to
        /// be found on its own: out of the sitemap, `llms.txt` and search,
        /// with its Markdown.
        case linked
        case unlisted
    }

    struct PageIdentifier:
        StringIdentifier
    {
        public let rawValue: String

        public init(
            rawValue: String
        ) {
            self.rawValue = rawValue
        }
    }

}

public extension Site.Page {
    /// When a page's content was published and last changed in a way a
    /// reader would notice. Never the build's date, and not moved by a check
    /// that changed nothing: leave an unknown date out.
    struct Dates:
        Sendable,
        Hashable
    {
        public var published: Site.Profile.Day?
        public var modified: Site.Profile.Day?

        public init(
            published: Site.Profile.Day? = nil,
            modified: Site.Profile.Day? = nil
        ) {
            self.published = published
            self.modified = modified
        }

        /// The last change, or the publication when nothing changed since.
        public var last: Site.Profile.Day? {
            modified ?? published
        }
    }

    /// What sort of page it is.
    enum Kind:
        String,
        Sendable,
        Hashable,
        Codable,
        CaseIterable
    {
        case home
        /// One service or offer.
        case service
        /// A page that lists others (an overview, a category).
        case hub
        case article
        /// An interactive tool or calculator.
        case tool
        case contact
        case about
        /// Where the business works.
        case area
        case reviews
        case news
        case legal
        /// Sourced figures on one topic.
        case statistics

        /// The JSON-LD types a page of this kind should carry (any one of
        /// them); empty when nothing is expected.
        public var expectedSchema: [String] {
            switch self {
            case .home: return ["Organization", "LocalBusiness"]
            case .service: return ["Service", "Offer", "Product"]
            case .hub: return ["ItemList", "CollectionPage"]
            case .article: return ["Article", "BlogPosting", "NewsArticle"]
            // a business's own reviews, or reviews from another site (a
            // Business Profile), aren't eligible: nothing is expected
            // (plans code/sdks/google/products/search-structured-data.md)
            case .statistics: return ["Article"]
            case .reviews, .tool, .contact, .about, .area, .news, .legal: return []
            }
        }

        /// Kinds that may be short (no thin-content check).
        public var mayBeShort: Bool {
            switch self {
            case .tool, .contact, .legal, .reviews: return true
            default: return false
            }
        }
    }
}

public extension Site {
    /// A site: its host, where it is served, and its pages. `@Site` generates
    /// the conformance from the type's `@Page` members.
    protocol Declaring:
        Sendable
    {
        static var host: String { get }
        /// Absolute base for canonical URLs and links from other sites;
        /// defaults to `https://<host>`.
        static var canonicalBase: URL { get }
        /// Exceptions and severities for the site diagnostics.
        static var diagnostics: Site.Diagnostics { get }
        /// Every page, in declaration order. Parents come from paths: a page's
        /// parent is the page whose path is its path minus the last segment.
        static var pages: [Site.Page] { get }
        /// The organization behind the site (`Site.Profile`): JSON-LD,
        /// `facts.json` and the profile part of `llms.txt` derive from it.
        /// Defaults to none.
        static var profile: Site.Profile? { get }
        /// Where the site's navigation differs from the projection of its
        /// pages (`Site.Navigation`). Defaults to the plain projection.
        static var navigation: Site.Navigation { get }
        /// Whether indexes list the site at all. `.unlisted` makes every page
        /// unlisted, whatever the page says: a site behind sign-in, or one
        /// that is not public yet. Defaults to `.listed`.
        static var listing: Site.Listing { get }
        /// What changed on its pages and when it went live: the pages'
        /// dates, histories and news read it. Defaults to none.
        static var revisions: Site.Revisions { get }
    }
}

public extension Site.Declaring {
    static var listing: Site.Listing {
        .listed
    }

    /// Whether indexes list `page`: both the site and the page are listed.
    /// The one rule for the sitemap, `llms.txt`, `noindex`, the menu and
    /// the diagnostics.
    static func isListed(
        _ page: Site.Page
    ) -> Bool {
        listing == .listed && page.listing == .listed
    }

    /// Whether `page` is projected as Markdown, on a site that does: every
    /// page but the unlisted.
    static func hasMarkdown(
        _ page: Site.Page
    ) -> Bool {
        listing != .unlisted && page.listing != .unlisted
    }

    /// What indexes make of `page`: the stricter of the site's and its own.
    static func effectiveListing(
        of page: Site.Page
    ) -> Site.Listing {
        if isListed(page) { return .listed }
        return hasMarkdown(page) ? .linked : .unlisted
    }

    static var canonicalBase: URL {
        var components = URLComponents()
        components.scheme = "https"
        components.host = host
        return components.url ?? URL(fileURLWithPath: "/")
    }
}
