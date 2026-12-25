import Foundation
import HTML
import Primitives
import StructuredData

// The search content checks: the parts of Google's guidance on generated
// content, authorship, dates and previews that a build can decide for
// certain. What needs judgement (is it original, is it true, does it help)
// is not here but in the web guide's chapter 15, Search and generated
// content (artifacts guides/web/15-search-and-generated-content.md), which
// has each rule's source. Warnings and notices only.
//
// Not checked: dates in the future, which would make a build's findings
// depend on the day it runs.

// MARK: - Rules

public extension Site.DiagnosticRule {
    /// Text a chatbot or a template left behind: nobody read the page.
    static let aiResidue: Self = "content.ai_residue"
    /// An article dates itself in its markup but not to its readers.
    static let bylineDate: Self = "content.byline_date"
    static let articleType: Self = "schema.article_type"
    static let schemaAuthor: Self = "schema.author"
    static let schemaAuthorLink: Self = "schema.author_link"
    static let schemaDates: Self = "schema.dates"
    /// A share or structured-data image a crawler can't fetch.
    static let metaImage: Self = "link.meta_image"
    /// A listed page that forbids its own snippet: out of AI features too.
    static let snippetAllowed: Self = "index.snippet_allowed"
    static let imageFilename: Self = "img.filename"
    /// The sitemap's `lastmod` against the pages' own dates.
    static let sitemapDates: Self = "index.sitemap_dates"
    /// The site's revisions (`Site.Revisions`) hold together.
    static let revisionsValid: Self = "revisions.valid"
    /// Revisions that aren't live yet: what a launch still has to date.
    static let revisionsPending: Self = "revisions.pending"

    /// The search content checks (2026-12-24), in report order.
    static let searchContent: [Self] = [
        .aiResidue, .bylineDate,
        .articleType, .schemaAuthor, .schemaAuthorLink, .schemaDates,
        .metaImage, .snippetAllowed, .imageFilename,
    ]

    /// The search checks on the site as a whole (2026-12-25).
    static let searchSite: [Self] = [.sitemapDates, .revisionsValid, .revisionsPending]

    /// Search content checks that only advise (notices).
    static let searchContentAdvisory: Set<Self> = [
        .bylineDate, .articleType, .schemaAuthorLink, .imageFilename, .revisionsPending,
    ]

    /// What a search content rule checks, in one line; nil for other rules.
    var searchContentExplanation: String? {
        switch self {
        case .aiResidue: return "No chatbot or template leftovers in text, titles, descriptions, alt texts or links"
        case .bylineDate: return "An article shows the date its markup gives, in a <time datetime>"
        case .articleType: return "Articles are marked up as Article, NewsArticle or BlogPosting, the types Google reads"
        case .schemaAuthor: return "Article authors are people or organizations, one per entry, by name only, never an AI"
        case .schemaAuthorLink: return "Article authors have a url or sameAs that identifies them"
        case .schemaDates: return "Article dates are ISO 8601, times have a timezone, and modified isn't before published"
        case .metaImage: return "Share and structured-data images are absolute URLs this build serves"
        case .snippetAllowed: return "Listed pages allow a snippet (needed for Google's results and AI features)"
        case .imageFilename: return "Image files have descriptive names (not image1.jpg)"
        case .sitemapDates: return "The sitemap's lastmod is a valid date and the one the article's markup gives"
        case .revisionsValid: return "Revisions are about declared pages and aren't published before they started"
        case .revisionsPending: return "Every revision has the date it went live"
        default: return nil
        }
    }
}

// MARK: - Lists

public extension Site.Thresholds {
    /// Phrases only an unread chatbot answer or an unfilled template leaves
    /// on a page. Style tells belong in `giveaways`; this list holds what is
    /// never right in published text.
    static let defaultResidue: [String] = [
        "as an ai language model", "as an ai assistant", "as a large language model",
        "as of my last knowledge update", "as of my last update",
        "als ai-taalmodel", "als een ai-taalmodel", "als ai-assistent", "als een ai-assistent",
        "oaicite", "contentreference[", "turn0search", "citeturn0",
        "utm_source=chatgpt.com", "utm_source=openai", "utm_source=perplexity",
        "[insert ", "[your name", "[company name", "[voeg ", "[jouw naam", "[bedrijfsnaam",
        "lorem ipsum",
    ]

    /// Names of AI products and of AI itself, as a whole author name.
    static let machineAuthors: Set<String> = [
        "ai", "artificial intelligence", "kunstmatige intelligentie", "chatgpt", "gpt", "openai",
        "claude", "claude code", "anthropic", "gemini", "google gemini", "copilot", "perplexity",
    ]
}

// MARK: - The checks

/// Finds `Thresholds.residue` in one pass, compiled once per run.
struct ResidueSearch {
    private let expression: NSRegularExpression?

    init(
        _ phrases: [String]
    ) {
        let pattern = phrases.map(NSRegularExpression.escapedPattern(for:)).joined(separator: "|")
        expression = phrases.isEmpty ? nil : try? NSRegularExpression(pattern: pattern, options: .caseInsensitive)
    }

    /// The distinct phrases in `text`, lowercased, in order of appearance.
    func found(
        in text: String
    ) -> [String] {
        guard let expression else { return [] }
        var out: [String] = []
        for match in expression.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let range = Range(match.range, in: text) else { continue }
            let phrase = text[range].lowercased().trimmingCharacters(in: .whitespaces)
            if !out.contains(phrase) { out.append(phrase) }
        }
        return out
    }
}

extension Site.Declaring {
    /// One page's search content checks, on what `standards` already read.
    /// They run on every declared page, listed or not, so a site that isn't
    /// indexed yet shows its problems before it is; only `snippetAllowed`
    /// is about listed pages.
    static func searchContent(
        href: String,
        isListed: Bool,
        content: [any HTMLNode],
        head: [HTMLElement],
        body: [Located],
        nodes: [OrderedJSON],
        base: String,
        residue: ResidueSearch,
        isServed: (String) -> Bool,
        environment: BuildEnvironment,
        report: (Site.DiagnosticRule, String?, String) -> Void,
        apply: (Site.DiagnosticRule, String) -> Void
    ) {
        // leftovers, wherever generated text goes
        apply(.aiResidue, href)
        let leftovers = residue.found(in: writtenText(head: head, body: content))
        if !leftovers.isEmpty {
            report(.aiResidue, href, "\"\(leftovers.prefix(4).joined(separator: "\", \""))\"")
        }

        // articles: type, authors, dates
        let articles = nodes.filter { $0.types.contains(where: isArticle) }
        if !articles.isEmpty {
            for rule in [Site.DiagnosticRule.articleType, .schemaAuthor, .schemaAuthorLink, .schemaDates] {
                apply(rule, href)
            }
        }
        var shownDates: Set<String>?
        for article in articles {
            if !article.types.contains(where: ["Article", "NewsArticle", "BlogPosting"].contains) {
                report(.articleType, href, "\(article.types.joined(separator: ", ")) isn't a type Google reads as an article; use Article, NewsArticle or BlogPosting")
            }
            let authors = authorProblems(article)
            for problem in authors.wrong { report(.schemaAuthor, href, problem) }
            for name in authors.unlinked { report(.schemaAuthorLink, href, "author \"\(name)\" has no url or sameAs") }
            for problem in dateProblems(article) { report(.schemaDates, href, problem) }

            let dates = ["datePublished", "dateModified"].compactMap { article[$0]?.scalarText }.map { String($0.prefix(10)) }
            if !dates.isEmpty {
                apply(.bylineDate, href)
                let shown = shownDates ?? timeElements(body)
                shownDates = shown
                if shown.isDisjoint(with: dates) {
                    report(.bylineDate, href, "the markup says \(dates.joined(separator: ", ")), but no <time datetime> on the page shows it")
                }
            }
        }

        // images only metadata names: no <img> would show them broken
        var images: [(source: String, url: String)] = head.compactMap { element in
            guard element.tag == .meta,
                  let key = element.attrs.value(for: "property") ?? element.attrs.value(for: "name"),
                  ["og:image", "twitter:image"].contains(key),
                  let url = element.attrs.value(for: "content")
            else {
                return nil
            }
            return (key, url)
        }
        for node in nodes {
            for key in ["image", "logo", "thumbnailUrl"] {
                images += urls(node[key]).map { ((node.types.first ?? "node") + "." + key, $0) }
            }
        }
        if !images.isEmpty {
            apply(.metaImage, href)
        }
        var seen: Set<String> = []
        for (source, url) in images where seen.insert(url).inserted {
            if url.hasPrefix(base + "/") {
                let path = String(url.dropFirst(base.count).prefix { $0 != "?" && $0 != "#" })
                if !isServed(path) {
                    report(.metaImage, href, "\(source) \(shortURL(path)) is named but not served")
                }
            } else if !url.hasPrefix("https://") {
                report(.metaImage, href, "\(source) \(shortURL(url)) isn't an absolute https URL")
            }
        }

        // a listed page that keeps itself out of results
        if isListed, environment.has(.indexed) {
            apply(.snippetAllowed, href)
            for element in head where element.tag == .meta {
                guard let name = element.attrs.value(for: "name")?.lowercased(), ["robots", "googlebot"].contains(name) else { continue }
                let blocking = snippetBlockers(element.attrs.value(for: "content") ?? "")
                if !blocking.isEmpty {
                    report(.snippetAllowed, href, "\(name) says \(blocking.joined(separator: ", ")) on a listed page")
                }
            }
            if body.contains(where: { [.main, .h1].contains($0.element.tag) && $0.element.attrs.value(for: "data-nosnippet") != nil }) {
                report(.snippetAllowed, href, "data-nosnippet covers the main content or its h1")
            }
        }

        // file names
        let sources = body.filter { $0.element.tag == .img }.compactMap { $0.element.attrs.value(for: "src") }
        if !sources.isEmpty {
            apply(.imageFilename, href)
            let generic = Set(sources.filter(hasGenericName)).sorted()
            if !generic.isEmpty {
                report(.imageFilename, href, generic.prefix(3).map(shortURL).joined(separator: ", "))
            }
        }
    }

    // MARK: - Helpers

    /// Everything on a page someone wrote or generated: title, meta
    /// contents, text, alt texts and link targets. Code samples are left
    /// out: they may quote anything.
    static func writtenText(
        head: [HTMLElement],
        body: [any HTMLNode]
    ) -> String {
        var parts: [String] = []
        for element in head {
            if element.tag == .title { parts.append(HTMLWalk.text(element.children)) }
            if element.tag == .meta, let content = element.attrs.value(for: "content") { parts.append(content) }
        }
        func visit(_ nodes: [any HTMLNode]) {
            for node in nodes {
                if let text = node as? HTMLText {
                    parts.append(text.text)
                } else if let raw = node as? HTMLRaw {
                    parts.append(raw.html.replacingOccurrences(
                        of: #"(?is)<(script|style|pre|code)\b.*?</\1>"#,
                        with: " ",
                        options: .regularExpression
                    ))
                } else if let element = node as? HTMLElement {
                    if [.script, .style, .pre, .code].contains(element.tag) { continue }
                    if element.attrs.value(for: Site.Inspection.marker) != nil { continue }
                    for attribute in ["alt", "href"] {
                        if let value = element.attrs.value(for: attribute) { parts.append(value) }
                    }
                    visit(element.children)
                } else {
                    visit(HTMLWalk.wrapped(node))
                }
            }
        }
        visit(body)
        return parts.joined(separator: "\n")
    }

    static func isArticle(
        _ type: String
    ) -> Bool {
        type.hasSuffix("Article") || type == "BlogPosting"
    }

    /// An article's authors against Google's author markup practices:
    /// what is wrong, and the names without a url or sameAs.
    static func authorProblems(
        _ article: OrderedJSON
    ) -> (wrong: [String], unlinked: [String]) {
        let authors: [OrderedJSON]
        switch article["author"] {
        case .array(let items)?: authors = items
        case .some(let one): authors = [one]
        case nil: return ([], [])
        }

        var wrong: [String] = []
        var unlinked: [String] = []
        for author in authors {
            if case .string(let name) = author {
                wrong.append("author \"\(name)\" is plain text; use a Person or Organization")
                continue
            }
            guard let name = author["name"]?.scalarText, !name.isEmpty else {
                // a reference to a node described elsewhere has its name there
                if author["@id"] == nil { wrong.append("an author has no name") }
                continue
            }
            let types = author.types
            let lower = name.lowercased()
            if types.isEmpty || types.contains("Thing") {
                wrong.append("author \"\(name)\" is neither a Person nor an Organization")
            }
            if Site.Thresholds.machineAuthors.contains(lower) {
                wrong.append("\"\(name)\" is the author; name the person responsible and say elsewhere how AI was used")
            }
            if let prefix = ["by ", "door ", "posted by ", "written by ", "geschreven door "].first(where: lower.hasPrefix) {
                wrong.append("author \"\(name)\" starts with \"\(prefix.trimmingCharacters(in: .whitespaces))\"; only the name belongs there")
            }
            if types.contains("Person"), [",", " & ", " and ", " en "].contains(where: lower.contains) {
                wrong.append("author \"\(name)\" looks like several people or a name with a title; give each their own entry")
            }
            if author["url"] == nil, author["sameAs"] == nil, author["@id"] == nil {
                unlinked.append(name)
            }
        }
        return (wrong, unlinked)
    }

    /// An article's dates: their form and their order.
    static func dateProblems(
        _ article: OrderedJSON
    ) -> [String] {
        var out: [String] = []
        var days: [String: String] = [:]
        for key in ["datePublished", "dateModified"] {
            guard let value = article[key]?.scalarText else { continue }
            let day = #"\d{4}-(0[1-9]|1[0-2])-(0[1-9]|[12]\d|3[01])"#
            let time = #"T([01]\d|2[0-3]):[0-5]\d(:[0-5]\d(\.\d+)?)?"#
            func fits(_ pattern: String) -> Bool {
                value.range(of: "^" + pattern + "$", options: .regularExpression) != nil
            }
            if fits(day) || fits(day + time + #"(Z|[+-]\d{2}:?\d{2})"#) {
                days[key] = String(value.prefix(10))
            } else if fits(day + time) {
                out.append("\(key) \(value) has a time but no timezone")
                days[key] = String(value.prefix(10))
            } else {
                out.append("\(key) \"\(value)\" isn't an ISO 8601 date")
            }
        }
        if let published = days["datePublished"], let modified = days["dateModified"], modified < published {
            out.append("dateModified \(modified) is before datePublished \(published)")
        }
        return out
    }

    /// The day an article's markup says it last changed.
    static func markedDay(
        _ nodes: [OrderedJSON]
    ) -> String? {
        nodes.filter { $0.types.contains(where: isArticle) }
            .compactMap { ($0["dateModified"] ?? $0["datePublished"])?.scalarText }
            .map { String($0.prefix(10)) }
            .max()
    }

    /// What is wrong with a sitemap's `lastmod`s: their form, and where they
    /// differ from `marked`, the days the pages' markup gives by URL.
    @_spi(Testing)
    public static func sitemapDateProblems(
        _ sitemap: String,
        marked: [String: String]
    ) -> [String] {
        let day = #"\d{4}-(0[1-9]|1[0-2])-(0[1-9]|[12]\d|3[01])"#
        let time = #"T([01]\d|2[0-3]):[0-5]\d(:[0-5]\d(\.\d+)?)?(Z|[+-]\d{2}:\d{2})"#
        var out: [String] = []
        for entry in matches(sitemap, #"(?s)<url>(.*?)</url>"#) {
            guard let url = matches(entry, #"<loc>([^<]+)</loc>"#).first else { continue }
            let own = marked[url]
            guard let value = matches(entry, #"<lastmod>([^<]*)</lastmod>"#).first else {
                if let own { out.append("\(url) has no lastmod, but its markup says \(own)") }
                continue
            }
            if value.range(of: "^\(day)(\(time))?$", options: .regularExpression) == nil {
                out.append("\(url): lastmod \"\(value)\" isn't a date, or has a time without a timezone")
            } else if let own, own != value.prefix(10) {
                out.append("\(url): lastmod \(value), but its markup says \(own)")
            }
        }
        return out
    }

    /// The days the page's shown `<time datetime>` elements give.
    static func timeElements(
        _ body: [Located]
    ) -> Set<String> {
        var out: Set<String> = []
        for located in body where !located.hidden {
            if let value = located.element.attrs.value(for: "datetime") {
                out.insert(String(value.prefix(10)))
            }
            for case let raw as HTMLRaw in located.element.children {
                out.formUnion(matches(raw.html, #"<time[^>]*\sdatetime="([^"]{10})"#))
            }
        }
        return out
    }

    /// The URLs of an image property: a URL, an ImageObject or a list.
    static func urls(
        _ value: OrderedJSON?
    ) -> [String] {
        switch value {
        case .string(let url)?: return [url]
        case .array(let items)?: return items.flatMap { urls($0) }
        case .object?: return urls(value?["contentUrl"] ?? value?["url"])
        default: return []
        }
    }

    /// The directives in a robots meta that keep a page out of results or
    /// without a snippet.
    static func snippetBlockers(
        _ content: String
    ) -> [String] {
        content.lowercased()
            .split(separator: ",")
            .map { $0.filter { !$0.isWhitespace } }
            .filter { ["noindex", "none", "nosnippet", "max-snippet:0"].contains($0) }
    }

    /// `image1.jpg`, `IMG_2041.jpeg`, `screenshot.png`.
    static func hasGenericName(
        _ url: String
    ) -> Bool {
        !url.hasPrefix("data:") && url.range(
            of: #"(?i)(^|/)(image|img|dsc|dscn|photo|foto|picture|afbeelding|screenshot|untitled)[-_ ]?\d*\.[a-z]+([?#].*)?$"#,
            options: .regularExpression
        ) != nil
    }

    /// The author and date problems of one JSON-LD block's articles: what
    /// tests feed it.
    @_spi(Testing)
    public static func articleProblems(
        jsonLD: String
    ) -> [String] {
        guard let json = try? OrderedJSON.parse(jsonLD) else { return ["unparsed"] }
        return json.typedNodes.filter { $0.types.contains(where: isArticle) }.flatMap {
            authorProblems($0).wrong + dateProblems($0)
        }
    }
}
