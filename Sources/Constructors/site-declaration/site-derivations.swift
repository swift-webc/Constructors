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
        /// `llms-full.txt` beside `llms.txt`.
        public var markdown: MarkdownProjection?
        /// The build inspector (`Site.Inspection`), in builds with
        /// `.inspection` only: a panel on every page and `/_build/`.
        public var inspection: Inspection?

        /// How `llms.txt` is laid out.
        public struct LLMs:
            Sendable,
            Hashable
        {
            /// The heading for top-level pages outside any section.
            public var pagesTitle: String

            public init(
                pagesTitle: String = "Pages"
            ) {
                self.pagesTitle = pagesTitle
            }
        }

        public init(
            sitemap: Bool = false,
            robots: Bool = false,
            llms: LLMs? = nil,
            facts: Bool = false,
            markdown: MarkdownProjection? = nil,
            inspection: Inspection? = nil
        ) {
            self.sitemap = sitemap
            self.robots = robots
            self.llms = llms
            self.facts = facts
            self.markdown = markdown
            self.inspection = inspection
        }

        public static let none = Derivations()

        /// Sitemap, robots, `llms.txt` and, with a profile, `facts.json`.
        public static func standard(
            llms: LLMs = .init(),
            markdown: MarkdownProjection? = nil,
            inspection: Inspection? = nil
        ) -> Derivations {
            Derivations(sitemap: true, robots: true, llms: llms, facts: true, markdown: markdown, inspection: inspection)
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
        page.listing == .unlisted || !environment.has(.indexed)
    }

    /// The derived files for `environment`'s build, at their paths.
    static func derivedFiles(
        _ derivations: Site.Derivations,
        in environment: BuildEnvironment,
        head: Site.Head?
    ) -> [(StandardPath, String)] {
        let visible = pages(in: environment)
        let listed = visible.filter { $0.listing == .listed }
        let base = canonicalBase.absoluteString
        let root = base.hasSuffix("/") ? String(base.dropLast()) : base

        func url(_ page: Site.Page) -> String {
            root + page.href
        }

        var files: [(StandardPath, String)] = []

        let writesSitemap = derivations.sitemap && environment.has(.indexed)

        if writesSitemap {
            files.append((StandardPath(rawPath: "sitemap.xml"), Site.DerivedText.sitemap(listed.map(url))))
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
            files.append(
                (
                    StandardPath(rawPath: "llms.txt"),
                    Site.DerivedText.llms(
                        name: head?.siteName ?? host,
                        description: head?.description ?? home?.summary,
                        pages: listed.filter { !$0.path.isEmpty },
                        // the pages' Markdown when the site projects it
                        url: derivations.markdown == nil ? url : { root + $0.markdownHref },
                        layout: llms,
                        preamble: profile?.llmsSections(url: url) ?? ""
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
        public static func sitemap(
            _ urls: [String]
        ) -> String {
            var out = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
            out += "<urlset xmlns=\"http://www.sitemaps.org/schemas/sitemap/0.9\">\n"
            for url in urls {
                out += "    <url>\n        <loc>\(escapeXML(url))</loc>\n    </url>\n"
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
