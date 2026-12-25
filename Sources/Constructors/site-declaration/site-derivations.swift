import Foundation
import Path
import Primitives

public extension Site {
    /// Files derived from the declaration and the build rather than kept as
    /// sources: `sitemap.xml`, `robots.txt`, `llms.txt`. A source file at one
    /// of their paths fails the build (duplicate path), so a copied file
    /// can't silently win.
    struct Derivations:
        Sendable
    {
        /// `sitemap.xml`: listed pages, in builds with `.indexed` only.
        public var sitemap: Bool
        /// `robots.txt`: allow and point at the sitemap in indexed builds,
        /// disallow everything otherwise.
        public var robots: Bool
        /// `llms.txt`, when set.
        public var llms: LLMs?
        /// `facts.json` from the site's profile (when it declares one).
        public var facts: Bool
        /// The Markdown projection (D8): `{page}.md` beside every listed
        /// page, linked from its head and from `llms.txt`, and
        /// `llms-full.txt` beside `llms.txt` (unless `LLMs.full` is off).
        public var markdown: MarkdownProjection?
        /// A page's dates, for the sitemap's `lastmod`, when the site keeps
        /// its revisions elsewhere (release notes); nil reads the
        /// declaration (`Site.Declaring.dates(of:)`).
        public var dates: (@Sendable (Site.Page) -> Site.Page.Dates)?

        /// How `llms.txt` is laid out.
        public struct LLMs:
            Sendable,
            Hashable
        {
            /// The heading for top-level pages outside any section.
            public var pagesTitle: String
            /// Whether `llms-full.txt` (every page's Markdown in one file)
            /// goes beside it, on a site that projects Markdown. Off for a
            /// site too large to read in one go; its pages keep their own.
            public var full: Bool
            public var scope: Scope

            /// Which listed pages the lists name.
            public enum Scope:
                Sendable,
                Hashable
            {
                case all
                /// Only the top-level pages, for a site of more pages than
                /// an index can hold. With Markdown, a line says how a
                /// page's address becomes its Markdown's, so a reader can
                /// go on from the links in a section.
                case sections
            }

            public init(
                pagesTitle: String = "Pages",
                full: Bool = true,
                scope: Scope = .all
            ) {
                self.pagesTitle = pagesTitle
                self.full = full
                self.scope = scope
            }
        }

        public init(
            sitemap: Bool = false,
            robots: Bool = false,
            llms: LLMs? = nil,
            facts: Bool = false,
            markdown: MarkdownProjection? = nil
        ) {
            self.sitemap = sitemap
            self.robots = robots
            self.llms = llms
            self.facts = facts
            self.markdown = markdown
        }

        public static let none = Derivations()

        /// Sitemap, robots, `llms.txt` and, with a profile, `facts.json`.
        public static func standard(
            llms: LLMs = .init(),
            markdown: MarkdownProjection? = nil
        ) -> Derivations {
            Derivations(sitemap: true, robots: true, llms: llms, facts: true, markdown: markdown)
        }
    }
}

public extension Site.Declaring {
    /// The pages that exist in `environment`'s build: visible themselves and
    /// under visible ancestors (the projection's rule), in declaration order.
    static func pages(
        in environment: BuildEnvironment
    ) -> [Site.Page] {
        let byPath = Dictionary(pages.map { ($0.path, $0) }, uniquingKeysWith: { first, _ in first })

        return pages.filter { page in
            (0...page.path.count).allSatisfy { length in
                byPath[Array(page.path.prefix(length))]?.audience.included(in: environment) ?? true
            }
        }
    }

    /// Whether a page carries `noindex` in `environment`'s build: unlisted,
    /// or a build that isn't indexed.
    static func isNoindex(
        _ page: Site.Page,
        in environment: BuildEnvironment
    ) -> Bool {
        !isListed(page) || !environment.has(.indexed)
    }

    /// The derived files for `environment`'s build, at their paths.
    static func derivedFiles(
        _ derivations: Site.Derivations,
        in environment: BuildEnvironment,
        head: Site.Head?
    ) -> [(StandardPath, String)] {
        let visible = pages(in: environment)
        let listed = visible.filter(isListed)
        let base = canonicalBase.absoluteString
        let root = base.hasSuffix("/") ? String(base.dropLast()) : base

        func url(_ page: Site.Page) -> String {
            root + page.href
        }

        var files: [(StandardPath, String)] = []

        let writesSitemap = derivations.sitemap && environment.has(.indexed)

        if writesSitemap {
            files.append((StandardPath(rawPath: "sitemap.xml"), Site.DerivedText.sitemap(
                listed.map { (url($0), (derivations.dates?($0) ?? dates(of: $0)).last) }
            )))
        }

        if derivations.robots {
            files.append(
                (
                    StandardPath(rawPath: "robots.txt"),
                    Site.DerivedText.robots(
                        indexed: environment.has(.indexed),
                        sitemap: writesSitemap ? root + "/sitemap.xml" : nil
                    )
                )
            )
        }

        if let llms = derivations.llms {
            let home = visible.first { $0.path.isEmpty }
            let named = listed.filter { llms.scope == .all ? !$0.path.isEmpty : $0.path.count == 1 }
            files.append(
                (
                    StandardPath(rawPath: "llms.txt"),
                    Site.DerivedText.llms(
                        name: head?.siteName ?? host,
                        description: head?.description ?? home?.summary,
                        pages: named,
                        // the pages' Markdown when the site projects it
                        url: derivations.markdown == nil ? url : { root + $0.markdownHref },
                        layout: llms,
                        preamble: (llms.scope == .sections && derivations.markdown != nil
                            ? Site.DerivedText.markdownAddresses(visible.filter(hasMarkdown), root: root)
                            : "")
                            + (profile?.llmsSections(url: url) ?? "")
                    )
                )
            )
        }

        if derivations.facts, let profile {
            files.append((StandardPath(rawPath: "facts.json"), profile.factsJSON(site: root + "/")))
        }

        return files
    }
}

public extension Site {
    /// The text of each derived file, from plain values.
    enum DerivedText {
        /// `lastmod` only for a page with a date to the day: Google reads it
        /// when it is consistently right, so an unknown one is left out.
        public static func sitemap(
            _ pages: [(url: String, modified: Site.Profile.Day?)]
        ) -> String {
            var out = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
            out += "<urlset xmlns=\"http://www.sitemaps.org/schemas/sitemap/0.9\">\n"
            for page in pages {
                out += "    <url>\n        <loc>\(escapeXML(page.url))</loc>\n"
                if let day = page.modified, day.precision == .day {
                    out += "        <lastmod>\(day)</lastmod>\n"
                }
                out += "    </url>\n"
            }
            out += "</urlset>\n"
            return out
        }

        public static func robots(
            indexed: Bool,
            sitemap: String?
        ) -> String {
            guard indexed else {
                return "User-agent: *\nDisallow: /\n"
            }
            var out = "User-agent: *\nAllow: /\n"
            if let sitemap {
                out += "\nSitemap: \(sitemap)\n"
            }
            return out
        }

        /// How a page's address becomes its Markdown's, read from `pages`,
        /// the ones that have it: the endings are what `markdownHref` adds
        /// to `href`, the count and the examples are theirs. Nothing here
        /// is stated apart from them. Empty without pages.
        static func markdownAddresses(
            _ pages: [Site.Page],
            root: String
        ) -> String {
            var forms: [(added: String, page: Site.Page)] = []
            for page in pages where !page.path.isEmpty && page.markdownHref.hasPrefix(page.href) {
                let added = String(page.markdownHref.dropFirst(page.href.count))
                if !forms.contains(where: { $0.added == added && $0.page.isFile == page.isFile }) {
                    forms.append((added, page))
                }
            }
            guard !forms.isEmpty else { return "" }
            let rules = forms.map { form in
                "add `\(form.added)` to an address that ends in \(form.page.isFile ? "a file name" : "`/`")"
                    + " (`\(root + form.page.href)` → `\(root + form.page.markdownHref)`)"
            }
            return "\nOnly the sections are listed here. \(pages.count) pages are also Markdown: "
                + rules.joined(separator: "; ") + ".\n"
        }

        /// The llmstxt.org layout: `# name`, `> description`, the `preamble`
        /// (the profile's sections), then one `##`
        /// list per top-level section (its own page first), with top-level
        /// pages outside sections under `layout.pagesTitle`.
        public static func llms(
            name: String,
            description: String?,
            pages: [Site.Page],
            url: (Site.Page) -> String,
            layout: Derivations.LLMs,
            preamble: String = ""
        ) -> String {
            func line(_ page: Site.Page) -> String {
                "- [\(page.title)](\(url(page)))" + (page.summary.map { ": \($0)" } ?? "")
            }

            let sections = pages.filter { page in
                page.path.count == 1 && pages.contains { $0.path.count > 1 && $0.path.first == page.path.first }
            }
            let sectionKeys = Set(sections.compactMap(\.path.first))
            let loose = pages.filter { $0.path.count == 1 && !sectionKeys.contains($0.path[0]) }

            var out = "# \(name)\n"
            if let description, !description.isEmpty {
                out += "\n> \(description)\n"
            }

            // the organization (about, services) before the page lists
            out += preamble

            if !loose.isEmpty {
                out += "\n## \(layout.pagesTitle)\n\n" + loose.map(line).joined(separator: "\n") + "\n"
            }

            for section in sections {
                let members = pages.filter { $0.path.first == section.path.first }
                out += "\n## \(section.title)\n\n" + members.map(line).joined(separator: "\n") + "\n"
            }

            return out
        }

        static func escapeXML(
            _ text: String
        ) -> String {
            text
                .replacingOccurrences(of: "&", with: "&amp;")
                .replacingOccurrences(of: "<", with: "&lt;")
                .replacingOccurrences(of: ">", with: "&gt;")
        }
    }
}
