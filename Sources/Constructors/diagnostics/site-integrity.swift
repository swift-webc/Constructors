import Foundation
import HTML
import Primitives
import StructuredData

// The integrity checks: whether a built page holds together. Ids and what
// points at them, entities across pages, links that only the menu makes,
// paid links, markup shown as text. From a comparison with open rule sets
// (squirrelscan, SEOnaut, geo-lint) on 2026-12-25. Warnings and notices
// only; `build.internal_host` is a build rule and lives with those.

// MARK: - Rules

public extension Site.DiagnosticRule {
    /// Two elements on a page share an id: anchors and labels find the first.
    static let duplicateID: Self = "html.duplicate_id"
    /// A label, description or popover names an id that isn't on the page.
    static let danglingReference: Self = "html.dangling_idref"
    /// Markdown, a template or a Swift value printed as text.
    static let unrendered: Self = "content.unrendered"
    static let schemaWebsite: Self = "schema.website"
    /// One `@id`, one entity: across the whole site.
    static let entityConsistent: Self = "schema.entity_consistent"
    /// Linked from headers, footers and menus, never from a page's content.
    static let chromeOnly: Self = "graph.chrome_only"
    static let externalInsecure: Self = "link.external_insecure"
    static let sponsoredLink: Self = "link.sponsored"

    /// The integrity checks (2026-12-25), in report order.
    static let integrity: [Self] = [
        .duplicateID, .danglingReference, .unrendered,
        .schemaWebsite, .entityConsistent,
        .chromeOnly, .externalInsecure, .sponsoredLink,
    ]

    /// Integrity checks that only advise (notices).
    static let integrityAdvisory: Set<Self> = [.chromeOnly, .externalInsecure]

    /// What an integrity rule checks, in one line; nil for other rules.
    var integrityExplanation: String? {
        switch self {
        case .duplicateID: return "Every id is on one element of its page"
        case .danglingReference: return "Labels, descriptions and popovers name an id that is on the page"
        case .unrendered: return "No Markdown, template or code values shown as text"
        case .schemaWebsite: return "The home page has a WebSite with name and url (Google's site name)"
        case .entityConsistent: return "One @id is one entity: same type, name, url, phone and email on every page"
        case .chromeOnly: return "Listed pages are linked from another page's content, not only from menus and footers"
        case .externalInsecure: return "Links to other sites use https"
        case .sponsoredLink: return "Paid links carry rel=\"sponsored\" (or nofollow)"
        default: return nil
        }
    }
}

public extension Site.Thresholds {
    /// Parts of an address that only affiliate links have.
    static let defaultPaidMarkers: [String] = [
        "awin1.com/", "partner.bol.com/", "tradetracker.net/", "amzn.to/",
    ]
}

// MARK: - A page's markup

/// What the rendered markup says that the element tree can't: some nodes
/// only produce their tags when rendered.
struct MarkupReading {
    /// Ids on more than one element, in order.
    let duplicateIDs: [String]
    /// `for="name"` and the like whose id isn't on the page, in order.
    let dangling: [String]
    let elements: Int
    let inlineStyleBytes: Int
    let inlineScriptBytes: Int
    let inlineSVGBytes: Int

    private static let tag = expression(#"<[a-zA-Z](?:[^>"']|"[^"]*"|'[^']*')*+>"#)
    // aria-controls is left out: what it names may only exist once opened
    private static let attribute = expression(
        #"\s(id|for|form|list|popovertarget|commandfor|aria-labelledby|aria-describedby)="([^"]*)""#
    )
    private static let inert = expression(#"(?is)<!--.*?-->|<(script|style|template)\b[^>]*>.*?</\1>"#)
    private static let style = expression(#"(?is)<style\b[^>]*>(.*?)</style>"#)
    private static let script = expression(#"(?is)<script\b(?![^>]*\ssrc=)[^>]*>(.*?)</script>"#)
    private static let svg = expression(#"(?is)(<svg\b.*?</svg>)"#)

    /// `ids`: every id the page has anywhere, templates included.
    init(
        _ html: String,
        ids: Set<String>
    ) {
        let all = NSRange(html.startIndex..., in: html)
        let shown = Self.inert.stringByReplacingMatches(in: html, range: all, withTemplate: "")

        var elements = 0
        var tags = ""
        for match in Self.tag.matches(in: shown, range: NSRange(shown.startIndex..., in: shown)) {
            guard let range = Range(match.range, in: shown) else { continue }
            elements += 1
            tags += shown[range]
            tags += "\n"
        }
        self.elements = elements

        var seen: Set<String> = []
        var duplicates: [String] = []
        var dangling: [String] = []
        for match in Self.attribute.matches(in: tags, range: NSRange(tags.startIndex..., in: tags)) {
            guard let name = Range(match.range(at: 1), in: tags), let value = Range(match.range(at: 2), in: tags) else { continue }
            if tags[name] == "id" {
                let id = String(tags[value])
                if !id.isEmpty, !seen.insert(id).inserted, !duplicates.contains(id) { duplicates.append(id) }
                continue
            }
            for id in tags[value].split(whereSeparator: \.isWhitespace) where !ids.contains(String(id)) {
                let reference = "\(tags[name])=\"\(id)\""
                if !dangling.contains(reference) { dangling.append(reference) }
            }
        }
        self.duplicateIDs = duplicates
        self.dangling = dangling

        func bytes(_ expression: NSRegularExpression) -> Int {
            expression.matches(in: html, range: all).reduce(0) { sum, match in
                sum + (Range(match.range(at: 1), in: html).map { html[$0].utf8.count } ?? 0)
            }
        }
        inlineStyleBytes = bytes(Self.style)
        inlineScriptBytes = bytes(Self.script)
        inlineSVGBytes = bytes(Self.svg)
    }

    private static func expression(
        _ pattern: String
    ) -> NSRegularExpression {
        // the patterns are literals: one that doesn't compile fails every test
        try! NSRegularExpression(pattern: pattern)
    }
}

// MARK: - Entities across pages

/// The site's JSON-LD entities by `@id`, collected page by page.
struct EntityLedger {
    /// Values that identify an entity: a page may leave one out, not
    /// contradict another page's.
    private static let identifying = ["name", "url", "telephone", "email"]

    private var types: [String: [String: String]] = [:]
    private var values: [String: [String: [String: String]]] = [:]
    private var references: [String: String] = [:]

    var isEmpty: Bool {
        types.isEmpty && references.isEmpty
    }

    mutating func add(
        _ nodes: [OrderedJSON],
        on href: String
    ) {
        for node in nodes {
            if let id = node["@id"]?.scalarText {
                let type = node.types.sorted().joined(separator: ", ")
                if types[id]?[type] == nil { types[id, default: [:]][type] = href }
                for key in Self.identifying {
                    guard let value = node[key]?.scalarText, values[id]?[key]?[value] == nil else { continue }
                    values[id, default: [:]][key, default: [:]][value] = href
                }
            }
            if case .object(let members) = node {
                for (_, value) in members { addReferences(in: value, on: href) }
            }
        }
    }

    /// Objects with nothing but an `@id`. Typed nodes are read on their own.
    private mutating func addReferences(
        in value: OrderedJSON,
        on href: String
    ) {
        switch value {
        case .array(let items):
            for item in items { addReferences(in: item, on: href) }
        case .object(let members):
            if members.count == 1, let id = value["@id"]?.scalarText {
                if references[id] == nil { references[id] = href }
            } else if value.types.isEmpty {
                for (_, value) in members { addReferences(in: value, on: href) }
            }
        default:
            break
        }
    }

    /// What contradicts itself, and references to this site's own entities
    /// (`base`) that no page describes. Another site's are its business.
    func problems(
        base: String
    ) -> [String] {
        func listed(_ found: [String: String]) -> String {
            found.sorted { $0.key < $1.key }.map { "\"\($0.key)\" on \($0.value)" }.joined(separator: ", ")
        }
        var out: [String] = []
        for (id, found) in types.sorted(by: { $0.key < $1.key }) where found.count > 1 {
            out.append("\(id) has different types: \(listed(found))")
        }
        for (id, keys) in values.sorted(by: { $0.key < $1.key }) {
            for (key, found) in keys.sorted(by: { $0.key < $1.key }) where found.count > 1 {
                out.append("\(id) has different values for \(key): \(listed(found))")
            }
        }
        for (id, href) in references.sorted(by: { $0.key < $1.key })
        where types[id] == nil && (id.hasPrefix(base + "/") || id.hasPrefix(base + "#") || id.hasPrefix("#")) {
            out.append("\(href) refers to \(id), which no page describes")
        }
        return out
    }
}

// MARK: - Text and links

extension Site.Declaring {
    /// Text nodes that show their source: `**bold**`, `](https://…`, `{{name}}`,
    /// `[object Object]`, `Optional("…")`, or a lone `undefined`, `null`, `NaN`.
    /// Code samples are left out.
    static func unrenderedText(
        _ nodes: [any HTMLNode]
    ) -> [String] {
        let pattern = #"\*\*[^\s*][^*\n]{0,80}\*\*|\]\(https?://|\{\{[^}\n]{0,40}|\[object [A-Z]\w*\]|\bOptional\(["\w]|^\s*(?:undefined|null|nil|NaN)\s*$"#
        guard let expression = try? NSRegularExpression(pattern: pattern) else { return [] }
        var out: [String] = []
        func visit(_ nodes: [any HTMLNode]) {
            for node in nodes {
                if let text = node as? HTMLText {
                    let value = text.text
                    for match in expression.matches(in: value, range: NSRange(value.startIndex..., in: value)) {
                        guard let range = Range(match.range, in: value) else { continue }
                        let found = value[range].trimmingCharacters(in: .whitespacesAndNewlines)
                        if !out.contains(found) { out.append(found) }
                    }
                } else if let element = node as? HTMLElement {
                    if [.script, .style, .pre, .code].contains(element.tag) { continue }
                    if element.attrs.value(for: Site.Inspection.marker) != nil { continue }
                    visit(element.children)
                } else {
                    visit(HTMLWalk.wrapped(node))
                }
            }
        }
        visit(nodes)
        return out
    }

    /// Whether a link is paid: declared so by the site
    /// (`Thresholds.paidLinks`), or an affiliate address by its form.
    static func isPaid(
        _ href: String,
        thresholds: Site.Thresholds
    ) -> Bool {
        if thresholds.paidLinks.contains(String(href.prefix { $0 != "#" && $0 != "?" })) { return true }
        if thresholds.paidMarkers.contains(where: href.contains) { return true }
        return href.contains("://www.amazon.") && (href.contains("?tag=") || href.contains("&tag="))
    }
}

/// Addresses that only work on our own network or machine.
enum InternalAddress {
    /// The attributes a browser or crawler follows.
    static let attributes = ["href", "src", "action", "content", "poster"]

    static func matches(
        _ value: String
    ) -> Bool {
        if value.hasPrefix("file://") || value.hasPrefix("/Users/") { return true }
        guard let scheme = value.range(of: "://"), ["http", "https", "ws", "wss"].contains(value[..<scheme.lowerBound].lowercased()) else {
            return false
        }
        let host = value[scheme.upperBound...].prefix { !"/:?#".contains($0) }.lowercased()
        if host == "localhost" || host.hasSuffix(".localhost") || host.hasSuffix(".lan") || host.hasSuffix(".local") { return true }
        let parts = host.split(separator: ".", omittingEmptySubsequences: false).map { Int($0) }
        guard parts.count == 4, let first = parts[0], let second = parts[1], parts[2] != nil, parts[3] != nil else { return false }
        return first == 10 || first == 127 || (first == 192 && second == 168) || (first == 172 && (16...31).contains(second))
    }
}
