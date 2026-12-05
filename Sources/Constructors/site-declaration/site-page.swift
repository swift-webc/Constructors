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
        /// `noindex` (pages reached from emails, previews).
        public let listing: Listing
        /// The file type of a file page (`.text(.html)`: `/contact.html`,
        /// the form existing sites keep); nil for a directory page
        /// (`/contact/`).
        public let filetype: AnyFileType?

        public init(
            host: String,
            path: [String],
            title: String,
            summary: String? = nil,
            audience: Audience = .everyone,
            listing: Listing = .listed,
            file filetype: AnyFileType? = nil
        ) {
            self.host = host
            self.path = path
            self.title = title
            self.summary = summary
            self.audience = audience
            self.listing = listing
            self.filetype = filetype
        }

        public init<Declared: Site.Declaring>(
            _ site: Declared.Type,
            path: [String],
            title: String,
            summary: String? = nil,
            audience: Audience = .everyone,
            listing: Listing = .listed,
            file filetype: AnyFileType? = nil
        ) {
            self.init(
                host: Declared.host,
                path: path,
                title: title,
                summary: summary,
                audience: audience,
                listing: listing,
                file: filetype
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
    }
}

public extension Site.Declaring {
    static var canonicalBase: URL {
        var components = URLComponents()
        components.scheme = "https"
        components.host = host
        return components.url ?? URL(fileURLWithPath: "/")
    }
}
