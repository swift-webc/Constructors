import Foundation
import HTML
import Path
import Primitives

// MARK: - Evaluation

public extension Site {
    /// The diagnostics of a build with what each check ran on and the pages'
    /// measurements: the inspector's report counts passes from it.
    struct Evaluation:
        Sendable
    {
        public let findings: [Site.Diagnostic]
        public let checks: [Site.CheckRun]
        public let metrics: [String: Site.PageMetrics]

        public init(
            findings: [Site.Diagnostic],
            checks: [Site.CheckRun],
            metrics: [String: Site.PageMetrics]
        ) {
            self.findings = findings
            self.checks = checks
            self.metrics = metrics
        }
    }

    /// A check that ran in a build: on pages (their hrefs) or on the site
    /// as a whole. A page passes it when the check has no warning or error
    /// finding on that page; a check that ran on nothing didn't apply.
    struct CheckRun:
        Sendable,
        Hashable,
        Codable
    {
        public enum Scope:
            String,
            Sendable,
            Hashable,
            Codable
        {
            case page
            case site
        }

        public let rule: Site.DiagnosticRule
        public let scope: Scope
        public let pages: [String]

        public init(
            rule: Site.DiagnosticRule,
            scope: Scope,
            pages: [String]
        ) {
            self.rule = rule
            self.scope = scope
            self.pages = pages
        }
    }

    /// A page's measurements (not checks: values to read and compare).
    struct PageMetrics:
        Sendable,
        Hashable,
        Codable
    {
        /// Words in the main content (no header, footer, navigation,
        /// dialogs or scripts).
        public let words: Int
        /// Words before the first `<h2>` in the main content.
        public let introWords: Int
        public let title: String
        public let description: String
        public let titleLength: Int
        public let descriptionLength: Int
        /// The document's bytes.
        public let htmlBytes: Int
        /// The document and every stylesheet, script and image it loads up
        /// front (lazy images left out) that the build serves, each once.
        public let pageBytes: Int
        /// The JSON-LD `@type`s on the page.
        public let schemaTypes: [String]
    }
}

// MARK: - Rules

public extension Site.DiagnosticRule {
    static let titleLength: Self = "meta.title_length"
    static let titleFrontLoaded: Self = "meta.title_front_loaded"
    static let multipleTags: Self = "meta.multiple_tags"
    static let descriptionLength: Self = "meta.description_length"
    static let viewport: Self = "meta.viewport"
    static let canonicalSelf: Self = "index.canonical_self"
    static let sitemapConsistency: Self = "index.sitemap_consistency"
    static let robotsConsistency: Self = "index.robots_consistency"
    static let openGraph: Self = "social.open_graph"
    static let openGraphURL: Self = "social.og_url_canonical"
    static let twitterCard: Self = "social.twitter_card"
    static let headingSkip: Self = "content.heading_skip"
    static let thin: Self = "content.thin"
    static let introLength: Self = "content.intro_length"
    static let aiGiveaways: Self = "content.ai_giveaways"
    static let emDash: Self = "content.em_dash"
    static let labelLists: Self = "content.label_lists"
    static let fragment: Self = "link.fragment"
    static let anchorGeneric: Self = "link.anchor_generic"
    static let assetBroken: Self = "link.asset_broken"
    static let insecure: Self = "link.insecure"
    static let weakInlinks: Self = "graph.weak_inlinks"
    static let noOutlinks: Self = "graph.no_outlinks"
    static let schemaParse: Self = "schema.parse"
    static let schemaOrganization: Self = "schema.organization"
    static let schemaBreadcrumb: Self = "schema.breadcrumb"
    static let imageAlt: Self = "img.alt"
    static let imageDimensions: Self = "img.dimensions"
    static let htmlSize: Self = "perf.html_size"
    static let pageWeight: Self = "perf.page_weight"
    static let scriptBlocking: Self = "perf.script_blocking"
    static let assetSize: Self = "perf.asset_size"
    static let lang: Self = "a11y.lang"
    static let singleMain: Self = "a11y.main"
    static let controlName: Self = "a11y.control_name"
    static let formLabel: Self = "a11y.form_label"
    static let tabindex: Self = "a11y.tabindex"
    static let ariaHiddenFocusable: Self = "a11y.aria_hidden_focusable"
    static let napConsistent: Self = "facts.nap_consistent"
    static let declared: Self = "meta.declared"
    static let termTitle: Self = "term.title"
    static let termHeading: Self = "term.h1"
    static let termIntro: Self = "term.intro"
    static let termCannibalization: Self = "term.cannibalization"
    static let schemaExpected: Self = "schema.expected"

    /// The standards (2026-12-05 first batch): warnings and notices only, so
    /// none of them can stop a public build until it is promoted.
    static let standards: [Self] = [
        .titleLength, .titleFrontLoaded, .multipleTags, .descriptionLength, .viewport,
        .canonicalSelf, .sitemapConsistency, .robotsConsistency,
        .openGraph, .openGraphURL, .twitterCard,
        .headingSkip, .thin, .introLength, .aiGiveaways, .emDash, .labelLists,
        .fragment, .anchorGeneric, .assetBroken, .insecure, .weakInlinks, .noOutlinks,
        .schemaParse, .schemaOrganization, .schemaBreadcrumb,
        .imageAlt, .imageDimensions,
        .htmlSize, .pageWeight, .scriptBlocking, .assetSize,
        .lang, .singleMain, .controlName, .formLabel, .tabindex, .ariaHiddenFocusable,
        .napConsistent,
        .declared, .termTitle, .termHeading, .termIntro, .termCannibalization, .schemaExpected,
    ]

    /// Standards that only advise.
    static let advisory: Set<Self> = [
        .titleFrontLoaded, .twitterCard, .headingSkip, .thin, .introLength, .aiGiveaways,
        .emDash, .labelLists, .anchorGeneric, .weakInlinks, .noOutlinks,
        .schemaOrganization, .schemaBreadcrumb, .assetSize,
        .declared, .termHeading, .termIntro, .schemaExpected,
    ]
}

// MARK: - Thresholds and lists

public extension Site {
    /// The standards' limits and lists, per site (`Site.Diagnostics.thresholds`).
    /// The defaults come from the research of 2026-12-05; a site changes only
    /// what it must, and says why next to it.
    struct Thresholds:
        Sendable,
        Hashable
    {
        public var titleLength: ClosedRange<Int>
        public var descriptionLength: ClosedRange<Int>
        public var thinWords: Int
        public var introWords: Int
        /// Google's crawl limit for one HTML file.
        public var htmlBytes: Int
        /// What a page loads up front with its assets.
        public var pageBytes: Int
        public var stylesheetBytes: Int
        public var scriptBytes: Int
        public var genericAnchors: Set<String>
        /// Signs of machine-written text.
        public var giveaways: [String]

        public init(
            titleLength: ClosedRange<Int> = 30...65,
            descriptionLength: ClosedRange<Int> = 70...160,
            thinWords: Int = 300,
            introWords: Int = 80,
            htmlBytes: Int = 2_000_000,
            pageBytes: Int = 3_000_000,
            stylesheetBytes: Int = 150_000,
            scriptBytes: Int = 300_000,
            genericAnchors: Set<String> = Thresholds.defaultAnchors,
            giveaways: [String] = Thresholds.defaultGiveaways
        ) {
            self.titleLength = titleLength
            self.descriptionLength = descriptionLength
            self.thinWords = thinWords
            self.introWords = introWords
            self.htmlBytes = htmlBytes
            self.pageBytes = pageBytes
            self.stylesheetBytes = stylesheetBytes
            self.scriptBytes = scriptBytes
            self.genericAnchors = genericAnchors
            self.giveaways = giveaways
        }

        public static let standard = Thresholds()

        public static let defaultAnchors: Set<String> = [
            "lees meer", "meer lezen", "klik hier", "hier", "meer info", "meer informatie", "meer",
            "read more", "click here", "here", "more", "learn more",
        ]

        /// Distribb's list with a Dutch starter set (research 2026-12-05).
        public static let defaultGiveaways: [String] = [
            "speelt een cruciale rol", "speelt een belangrijke rol", "naadloos", "laten we erin duiken",
            "in de wereld van vandaag", "in de snel veranderende wereld", "het is belangrijk om te onthouden",
            "kortom,", "een reis", "duik in", "ontdek de geheimen", "experts zeggen", "onderzoek toont aan dat",
            "plays a pivotal role", "plays a crucial role", "seamless", "let's dive in", "in today's world",
            "in the ever-evolving", "it's important to note", "delve into", "unlock the secrets",
        ]
    }
}

// MARK: - The checks

/// An element with where it sits.
struct Located {
    let element: HTMLElement
    /// Inside a closed dialog, a popover or a template: not shown at load.
    let hidden: Bool
    /// Inside header, footer or nav: the page's chrome.
    let chrome: Bool
    let inMain: Bool
    let inLabel: Bool
}

extension Site.Declaring {
    // swiftlint:disable:next function_body_length cyclomatic_complexity
    static func standards(
        documents: [(href: String, document: HTMLDocument)],
        declared: [String: Site.Page],
        visible: [Site.Page],
        indexableHrefs: Set<String>,
        served: Set<String>,
        inbound: [String: Int],
        tree: ArtifactTree,
        environment: BuildEnvironment,
        thresholds: Site.Thresholds,
        report: (Site.DiagnosticRule, String?, String) -> Void,
        apply: (Site.DiagnosticRule, String) -> Void,
        applySite: (Site.DiagnosticRule) -> Void
    ) -> [String: Site.PageMetrics] {
        let listed = Set(visible.filter { $0.listing == .listed }.map(\.href))
        let base = canonicalBase.absoluteString.hasSuffix("/") ? String(canonicalBase.absoluteString.dropLast()) : canonicalBase.absoluteString
        let brand = profile?.identity.name.value
        let telephone = profile?.identity.telephone?.value
        let navigation = navigationTree(in: environment)

        // entries by served URL, for sizes and fragment targets
        var entryByURL: [String: ArtifactTree.Entry] = [:]
        for entry in tree.entries {
            let path = entry.path.rendered(asRootPath: true)
            let url = path.hasSuffix("/index.html") ? String(path.dropLast("index.html".count)) : path
            entryByURL[url] = entry
            entryByURL[path] = entry
        }
        // sizes without the tree's byte cache (it would keep every rendered
        // page and asset alive), each measured once
        var sizes: [String: Int] = [:]
        func size(_ url: String) -> Int? {
            if let known = sizes[url] { return known }
            guard let entry = entryByURL[url], let bytes = try? tree.uncachedBytes(entry) else { return nil }
            sizes[url] = bytes.count
            return bytes.count
        }
        func strip(_ raw: String) -> String {
            String(raw.prefix { $0 != "#" && $0 != "?" })
        }
        func local(_ raw: String) -> Bool {
            raw.hasPrefix("/") && !raw.hasPrefix("//")
        }

        // anchor targets from the rendered pages: some nodes only produce
        // their markup (and ids) when rendered
        var idsByURL: [String: Set<String>] = [:]
        for (href, document) in documents {
            let bytes = (try? entryByURL[href].map { try tree.uncachedBytes($0) }) ?? Data(document.render().utf8)
            sizes[href] = bytes.count
            idsByURL[href] = Set(matches(String(decoding: bytes, as: UTF8.self), #"\s(?:id|name)="([^"]+)""#))
        }

        var metrics: [String: Site.PageMetrics] = [:]

        for (href, document) in documents {
            guard let page = declared[href] else { continue }
            let isListed = listed.contains(href)
            let head = HTMLWalk.elements(document.head)
            let body = locate(document.body)
            let shown = body.filter { !$0.hidden }

            func meta(_ key: String, _ value: String) -> [HTMLElement] {
                head.filter { $0.tag == .meta && $0.attrs.value(for: key) == value }
            }
            func content(_ elements: [HTMLElement]) -> String? {
                elements.first?.attrs.value(for: "content")
            }

            // head: title, description, viewport, canonical, social
            let titles = head.filter { $0.tag == .title }
            let title = titles.first.map { HTMLWalk.text($0.children) } ?? ""
            let descriptions = meta("name", "description")
            let description = content(descriptions) ?? ""
            let canonicals = head.filter { $0.tag == .link && $0.attrs.value(for: "rel") == "canonical" }
            let canonical = canonicals.first?.attrs.value(for: "href")
            let expectedCanonical = base + href

            if isListed {
                apply(.titleLength, href)
                if !thresholds.titleLength.contains(title.count) {
                    report(.titleLength, href, "title is \(title.count) characters (\(thresholds.titleLength.lowerBound)–\(thresholds.titleLength.upperBound)): \"\(title)\"")
                }
                if let brand, !page.path.isEmpty {
                    apply(.titleFrontLoaded, href)
                    if title.lowercased().hasPrefix(brand.lowercased()) {
                        report(.titleFrontLoaded, href, "title starts with the brand; lead with what the page is about")
                    }
                }
                apply(.descriptionLength, href)
                if !thresholds.descriptionLength.contains(description.count) {
                    report(.descriptionLength, href, description.isEmpty
                        ? "no meta description"
                        : "description is \(description.count) characters (\(thresholds.descriptionLength.lowerBound)–\(thresholds.descriptionLength.upperBound))")
                }
                apply(.canonicalSelf, href)
                if canonicals.count != 1 || canonical != expectedCanonical {
                    report(.canonicalSelf, href, canonicals.isEmpty
                        ? "no canonical link"
                        : "canonical is \(canonicals.count == 1 ? canonical ?? "" : "\(canonicals.count) links"), expected \(expectedCanonical)")
                }

                apply(.openGraph, href)
                let missing = ["og:title", "og:description", "og:image", "og:url", "og:type"].filter { content(meta("property", $0)) == nil }
                if !missing.isEmpty {
                    report(.openGraph, href, "missing \(missing.joined(separator: ", "))")
                }
                if let url = content(meta("property", "og:url")) {
                    apply(.openGraphURL, href)
                    if url != expectedCanonical {
                        report(.openGraphURL, href, "og:url is \(url), the canonical is \(expectedCanonical)")
                    }
                }
                apply(.twitterCard, href)
                if content(meta("name", "twitter:card")) == nil {
                    report(.twitterCard, href, "no twitter:card")
                }
            }

            apply(.multipleTags, href)
            if titles.count > 1 || descriptions.count > 1 {
                report(.multipleTags, href, "\(titles.count) <title>, \(descriptions.count) meta descriptions")
            }
            apply(.viewport, href)
            if meta("name", "viewport").isEmpty {
                report(.viewport, href, "no viewport meta")
            }

            apply(.scriptBlocking, href)
            let blocking = head.filter { element in
                element.tag == .script
                    && element.attrs.value(for: "src") != nil
                    && element.attrs.value(for: "defer") == nil
                    && element.attrs.value(for: "async") == nil
                    && element.attrs.value(for: "type") != "module"
            }
            if !blocking.isEmpty {
                report(.scriptBlocking, href, "\(blocking.count) blocking script\(blocking.count == 1 ? "" : "s") in <head>: \(blocking.compactMap { $0.attrs.value(for: "src").map(shortURL) }.prefix(3).joined(separator: ", "))")
            }

            // structured data
            var types: [String] = []
            for element in HTMLWalk.elements(document.head) + body.map(\.element)
            where element.tag == .script && element.attrs.value(for: "type") == "application/ld+json" {
                apply(.schemaParse, href)
                let text = element.children.map { node -> String in
                    if let raw = node as? HTMLRaw { return raw.html }
                    if let text = node as? HTMLText { return text.text }
                    return ""
                }.joined()
                guard let json = try? JSONSerialization.jsonObject(with: Data(text.utf8)) else {
                    report(.schemaParse, href, "a JSON-LD block doesn't parse")
                    continue
                }
                types += schemaTypes(json)
            }
            if page.path.isEmpty {
                apply(.schemaOrganization, href)
                if !types.contains(where: { $0.contains("Organization") || $0.contains("LocalBusiness") || $0.contains("ProfessionalService") }) {
                    report(.schemaOrganization, href, "no Organization or LocalBusiness on the home page")
                }
            }
            if isListed, navigation.trail(to: page).count >= 2 {
                apply(.schemaBreadcrumb, href)
                if !types.contains("BreadcrumbList") {
                    report(.schemaBreadcrumb, href, "nested in the menu but no BreadcrumbList")
                }
            }

            // document
            apply(.lang, href)
            if (document.attributes.html.value(for: "lang") ?? "").isEmpty {
                report(.lang, href, "no lang on <html>")
            }
            apply(.singleMain, href)
            let mains = shown.filter { $0.element.tag == .main }.count
            if mains != 1 {
                report(.singleMain, href, "\(mains) <main> elements")
            }

            // headings: the shown outline
            let levels: [HTMLTag: Int] = [.h1: 1, .h2: 2, .h3: 3, .h4: 4, .h5: 5, .h6: 6]
            let outline = shown.compactMap { levels[$0.element.tag] }
            if isListed {
                apply(.headingSkip, href)
                if let skip = zip(outline, outline.dropFirst()).first(where: { $1 > $0 + 1 }) {
                    report(.headingSkip, href, "h\(skip.0) is followed by h\(skip.1)")
                }
            }

            // content: the main text
            let main = body.first { $0.element.tag == .main }?.element
            let words = Self.words(main.map { mainText($0.children, stopAtH2: false) } ?? "")
            let intro = Self.words(main.map { mainText($0.children, stopAtH2: true) } ?? "")
            let text = (main.map { mainText($0.children, stopAtH2: false) } ?? "").lowercased()
            if isListed {
                if page.kind?.mayBeShort != true {
                    apply(.thin, href)
                }
                if page.kind?.mayBeShort != true, words.count < thresholds.thinWords {
                    report(.thin, href, "\(words.count) words in the main content (\(thresholds.thinWords) or more)")
                }
                apply(.introLength, href)
                if intro.count > thresholds.introWords {
                    report(.introLength, href, "\(intro.count) words before the first h2 (\(thresholds.introWords) at most)")
                }
                apply(.aiGiveaways, href)
                let found = thresholds.giveaways.filter { text.contains($0) }
                if !found.isEmpty {
                    report(.aiGiveaways, href, "\"\(found.prefix(4).joined(separator: "\", \""))\"")
                }
                apply(.emDash, href)
                let dashes = text.filter { $0 == "—" }.count
                if dashes > 0 {
                    report(.emDash, href, "\(dashes) em dash\(dashes == 1 ? "" : "es") in the main content")
                }
                apply(.labelLists, href)
                let labelled = shown.filter { located in
                    guard located.inMain, located.element.tag == .li else { return false }
                    guard let first = located.element.children.first(where: { !($0 is HTMLText && ($0 as? HTMLText)?.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == true) }) as? HTMLElement,
                          first.tag == .strong || first.tag == .b
                    else {
                        return false
                    }
                    return HTMLWalk.text(first.children).hasSuffix(":")
                }.count
                if labelled > 2 {
                    report(.labelLists, href, "\(labelled) list items start with a bold \"Label:\"")
                }
            }

            // declarations: kind and terms
            if isListed {
                apply(.declared, href)
                let missing = [page.kind == nil ? "kind" : nil, page.terms.isEmpty ? "terms" : nil].compactMap { $0 }
                if !missing.isEmpty {
                    report(.declared, href, "declares no \(missing.joined(separator: " or "))")
                }
                if let primary = page.terms.first?.lowercased() {
                    let terms = page.terms.map { $0.lowercased() }
                    apply(.termTitle, href)
                    if !title.lowercased().contains(primary) {
                        report(.termTitle, href, "\"\(primary)\" isn't in the title \"\(title)\"")
                    }
                    apply(.termHeading, href)
                    let h1 = shown.first { $0.element.tag == .h1 }.map { HTMLWalk.text($0.element.children).lowercased() } ?? ""
                    if !terms.contains(where: h1.contains) {
                        report(.termHeading, href, "no declared term in the h1 \"\(h1)\"")
                    }
                    apply(.termIntro, href)
                    let opening = words.prefix(100).joined(separator: " ").lowercased()
                    if !terms.contains(where: opening.contains) {
                        report(.termIntro, href, "no declared term in the first 100 words")
                    }
                }
                if let kind = page.kind, !kind.expectedSchema.isEmpty {
                    apply(.schemaExpected, href)
                    if !kind.expectedSchema.contains(where: { expected in types.contains { $0.contains(expected) } }) {
                        report(.schemaExpected, href, "a \(kind.rawValue) page carries none of \(kind.expectedSchema.joined(separator: ", "))")
                    }
                }
            }

            // links
            var outgoing = 0
            var reportedFragments: Set<String> = []
            for located in body where located.element.tag == .a {
                guard let raw = located.element.attrs.value(for: "href") else { continue }
                let label = HTMLWalk.text(located.element.children).lowercased().trimmingCharacters(in: .whitespacesAndNewlines)

                if isListed, !located.hidden, thresholds.genericAnchors.contains(label),
                   located.element.attrs.value(for: "aria-label") == nil {
                    report(.anchorGeneric, href, "link text \"\(label)\" to \(shortURL(raw))")
                }

                if raw.contains("#") {
                    let parts = raw.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false)
                    let path = String(parts[0])
                    let id = parts.count > 1 ? String(parts[1]) : ""
                    let target = path.isEmpty ? href : (local(path) ? strip(path) : nil)
                    if let target, !id.isEmpty, id != "top", let ids = idsByURL[target], !ids.contains(id),
                       reportedFragments.insert(raw).inserted {
                        report(.fragment, href, "\(shortURL(raw)): no element with id \"\(id)\" on \(target)")
                    }
                }
                if local(raw), strip(raw) != href, !strip(raw).isEmpty {
                    outgoing += 1
                }
            }
            apply(.fragment, href)
            if isListed {
                apply(.anchorGeneric, href)
                apply(.noOutlinks, href)
                if outgoing == 0 {
                    report(.noOutlinks, href, "no links to other pages of the site")
                }
                if !page.path.isEmpty {
                    apply(.weakInlinks, href)
                    if inbound[href, default: 0] == 1 {
                        report(.weakInlinks, href, "only one other page links here")
                    }
                }
            }

            // resources: broken, insecure, sizes; lazy images don't load up
            // front, so the page weight leaves them out
            var resources: [String] = []
            var eager: Set<String> = []
            for element in head + body.map(\.element) {
                let url: String?
                switch element.tag {
                case .img, .script, .iframe, .source, .audio, .video:
                    url = element.attrs.value(for: "src") ?? element.attrs.value(for: "srcset")?.split(separator: " ").first.map(String.init)
                case .link where element.attrs.value(for: "rel") == "stylesheet":
                    url = element.attrs.value(for: "href")
                default:
                    url = nil
                }
                guard let url else { continue }
                if url.hasPrefix("http://") {
                    report(.insecure, href, "\(shortURL(url)) over http")
                }
                if local(url) {
                    resources.append(strip(url))
                    if element.attrs.value(for: "loading") != "lazy" {
                        eager.insert(strip(url))
                    }
                }
            }
            apply(.insecure, href)
            apply(.assetBroken, href)
            for url in Set(resources).sorted() where !served.contains(url) && entryByURL[url] == nil {
                report(.assetBroken, href, "\(shortURL(url)) is named but not served")
            }

            apply(.assetSize, href)
            for url in Set(resources).sorted() {
                guard let bytes = size(url) else { continue }
                if url.hasSuffix(".css"), bytes > thresholds.stylesheetBytes {
                    report(.assetSize, href, "\(url) is \(bytes / 1000) KB (\(thresholds.stylesheetBytes / 1000) KB for a stylesheet)")
                }
                if url.hasSuffix(".js"), bytes > thresholds.scriptBytes {
                    report(.assetSize, href, "\(url) is \(bytes / 1000) KB (\(thresholds.scriptBytes / 1000) KB for a script)")
                }
            }

            let htmlBytes = size(href) ?? document.render().utf8.count
            let pageBytes = htmlBytes + eager.compactMap(size).reduce(0, +)
            apply(.htmlSize, href)
            if htmlBytes > thresholds.htmlBytes {
                report(.htmlSize, href, "the HTML is \(htmlBytes / 1000) KB (crawlers read \(thresholds.htmlBytes / 1_000_000) MB)")
            }
            apply(.pageWeight, href)
            if pageBytes > thresholds.pageBytes {
                report(.pageWeight, href, "the page loads \(pageBytes / 1000) KB up front with its assets (\(thresholds.pageBytes / 1_000_000) MB)")
            }

            // images
            let images = shown.filter { $0.element.tag == .img }
            apply(.imageAlt, href)
            let noAlt = images.filter { $0.element.attrs.value(for: "alt") == nil }
            if !noAlt.isEmpty {
                report(.imageAlt, href, "\(noAlt.count) image\(noAlt.count == 1 ? "" : "s") without alt: \(noAlt.compactMap { $0.element.attrs.value(for: "src").map(shortURL) }.prefix(3).joined(separator: ", "))")
            }
            apply(.imageDimensions, href)
            let unsized = images.filter { $0.element.attrs.value(for: "width") == nil || $0.element.attrs.value(for: "height") == nil }
            if !unsized.isEmpty {
                report(.imageDimensions, href, "\(unsized.count) image\(unsized.count == 1 ? "" : "s") without width and height: \(unsized.compactMap { $0.element.attrs.value(for: "src").map(shortURL) }.prefix(3).joined(separator: ", "))")
            }

            // accessibility
            apply(.controlName, href)
            let unnamed = body.filter { located in
                let element = located.element
                guard element.tag == .button || (element.tag == .a && element.attrs.value(for: "href") != nil) else { return false }
                return accessibleName(element).isEmpty
            }
            if !unnamed.isEmpty {
                report(.controlName, href, "\(unnamed.count) control\(unnamed.count == 1 ? "" : "s") without a name")
            }

            apply(.formLabel, href)
            let labelled = Set(body.filter { $0.element.tag == .label }.compactMap { $0.element.attrs.value(for: "for") })
            let unlabelled = body.filter { located in
                let element = located.element
                guard [.input, .select, .textarea].contains(element.tag) else { return false }
                let type = element.attrs.value(for: "type") ?? "text"
                if ["hidden", "submit", "button", "reset", "image"].contains(type) { return false }
                if located.inLabel { return false }
                if element.attrs.value(for: "aria-label") != nil || element.attrs.value(for: "aria-labelledby") != nil { return false }
                if let id = element.attrs.value(for: "id"), labelled.contains(id) { return false }
                return true
            }
            if !unlabelled.isEmpty {
                report(.formLabel, href, "\(unlabelled.count) field\(unlabelled.count == 1 ? "" : "s") without a label: \(unlabelled.compactMap { $0.element.attrs.value(for: "name") ?? $0.element.attrs.value(for: "id") }.prefix(3).joined(separator: ", "))")
            }

            apply(.tabindex, href)
            let positive = body.filter { Int($0.element.attrs.value(for: "tabindex") ?? "") ?? 0 > 0 }
            if !positive.isEmpty {
                report(.tabindex, href, "\(positive.count) positive tabindex")
            }

            apply(.ariaHiddenFocusable, href)
            let hiddenFocus = body.filter { located in
                guard located.element.attrs.value(for: "aria-hidden") == "true" else { return false }
                return ([located.element] + HTMLWalk.elements(located.element.children)).contains(where: focusable)
            }
            if !hiddenFocus.isEmpty {
                report(.ariaHiddenFocusable, href, "\(hiddenFocus.count) aria-hidden element\(hiddenFocus.count == 1 ? "" : "s") with something focusable")
            }

            // facts: the phone numbers on the page are the declared one
            if let telephone {
                apply(.napConsistent, href)
                let declaredDigits = digits(telephone)
                let numbers = body.compactMap { located -> String? in
                    guard located.element.tag == .a, let raw = located.element.attrs.value(for: "href"), raw.hasPrefix("tel:") else { return nil }
                    return String(raw.dropFirst(4))
                }
                let wrong = numbers.filter { digits($0) != declaredDigits }
                if !wrong.isEmpty {
                    report(.napConsistent, href, "tel: \(Set(wrong).sorted().joined(separator: ", ")) differs from \(telephone)")
                }
            }

            metrics[href] = Site.PageMetrics(
                words: words.count,
                introWords: intro.count,
                title: title,
                description: description,
                titleLength: title.count,
                descriptionLength: description.count,
                htmlBytes: htmlBytes,
                pageBytes: pageBytes,
                schemaTypes: Array(Set(types)).sorted()
            )
        }

        // one page per primary term
        var byTerm: [String: [String]] = [:]
        for page in visible where listed.contains(page.href) {
            if let primary = page.terms.first?.lowercased() {
                byTerm[primary, default: []].append(page.href)
                apply(.termCannibalization, page.href)
            }
        }
        for (term, pages) in byTerm.sorted(by: { $0.key < $1.key }) where pages.count > 1 {
            for href in pages {
                report(.termCannibalization, href, "\"\(term)\" is also the primary term of \(pages.filter { $0 != href }.joined(separator: ", "))")
            }
        }

        // the site: sitemap and robots against the declaration
        applySite(.sitemapConsistency)
        applySite(.robotsConsistency)
        let robots: String? = {
            if case .text(let text)? = tree.entry(.text(StandardPath(rawPath: "robots.txt")))?.artifact { return text }
            return nil
        }()
        if environment.has(.indexed) {
            if case .text(let sitemap)? = tree.entry(.text(StandardPath(rawPath: "sitemap.xml")))?.artifact {
                let locations = Set(matches(sitemap, #"<loc>([^<]+)</loc>"#))
                let expected = Set(visible.filter { $0.listing == .listed }.map { base + $0.href })
                for missing in expected.subtracting(locations).sorted() {
                    report(.sitemapConsistency, nil, "\(missing) is listed but not in the sitemap")
                }
                for extra in locations.subtracting(expected).sorted() {
                    report(.sitemapConsistency, nil, "\(extra) is in the sitemap but not a listed page")
                }
            }
            if let robots, robots.contains("Disallow: /\n") || robots.hasSuffix("Disallow: /") {
                report(.robotsConsistency, nil, "an indexed build disallows everything")
            }
        } else if let robots, !(robots.contains("Disallow: /\n") || robots.hasSuffix("Disallow: /")) {
            report(.robotsConsistency, nil, "a build that isn't indexed doesn't disallow crawling")
        }

        return metrics
    }

    // MARK: - Helpers

    /// Every element with where it sits; the inspector's panel is left out.
    static func locate(
        _ nodes: [any HTMLNode]
    ) -> [Located] {
        var out: [Located] = []
        func visit(_ nodes: [any HTMLNode], hidden: Bool, chrome: Bool, inMain: Bool, inLabel: Bool) {
            for node in nodes {
                guard let element = node as? HTMLElement else {
                    visit(HTMLWalk.wrapped(node), hidden: hidden, chrome: chrome, inMain: inMain, inLabel: inLabel)
                    continue
                }
                if element.attrs.value(for: Site.Inspection.marker) != nil { continue }
                let isHidden = hidden
                    || element.tag == .template
                    || (element.tag == .dialog && element.attrs.value(for: "open") == nil)
                    || element.attrs.value(for: "popover") != nil
                let isChrome = chrome || [.header, .footer, .nav].contains(element.tag)
                let isMain = inMain || element.tag == .main
                let isLabel = inLabel || element.tag == .label
                out.append(Located(element: element, hidden: isHidden, chrome: isChrome, inMain: isMain, inLabel: isLabel))
                visit(element.children, hidden: isHidden, chrome: isChrome, inMain: isMain, inLabel: isLabel)
            }
        }
        visit(nodes, hidden: false, chrome: false, inMain: false, inLabel: false)
        return out
    }

    /// A URL as a finding shows it: inline `data:` URIs by type and size,
    /// long ones cut.
    static func shortURL(
        _ url: String
    ) -> String {
        if url.hasPrefix("data:") {
            let type = url.dropFirst(5).prefix { $0 != ";" && $0 != "," }
            return "data:\(type) (inline, \(max(1, url.utf8.count / 1000)) KB)"
        }
        return url.count > 120 ? String(url.prefix(117)) + "…" : url
    }

    /// The raw HTML strings among `nodes` (rendered blocks the DSL carries
    /// as text).
    static func raw(
        _ nodes: [any HTMLNode]
    ) -> [String] {
        var out: [String] = []
        func visit(_ nodes: [any HTMLNode]) {
            for node in nodes {
                if let raw = node as? HTMLRaw {
                    out.append(raw.html)
                } else if let element = node as? HTMLElement {
                    visit(element.children)
                } else {
                    visit(HTMLWalk.wrapped(node))
                }
            }
        }
        visit(nodes)
        return out
    }

    /// The readable text of main content: no scripts, styles, templates,
    /// closed dialogs, popovers or chrome; up to the first `<h2>` when
    /// `stopAtH2`.
    static func mainText(
        _ nodes: [any HTMLNode],
        stopAtH2: Bool
    ) -> String {
        var out = ""
        var stopped = false
        func visit(_ nodes: [any HTMLNode]) {
            for node in nodes {
                if stopped { return }
                if let text = node as? HTMLText {
                    out += text.text + " "
                } else if let element = node as? HTMLElement {
                    if stopAtH2, element.tag == .h2 { stopped = true; return }
                    if [.script, .style, .template, .noscript, .svg, .nav, .header, .footer].contains(element.tag) { continue }
                    if element.tag == .dialog && element.attrs.value(for: "open") == nil { continue }
                    if element.attrs.value(for: "popover") != nil || element.attrs.value(for: Site.Inspection.marker) != nil { continue }
                    visit(element.children)
                } else {
                    visit(HTMLWalk.wrapped(node))
                }
            }
        }
        visit(nodes)
        return out
    }

    static func words(
        _ text: String
    ) -> [Substring] {
        text.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).filter { $0.contains(where: \.isLetter) }
    }

    static func accessibleName(
        _ element: HTMLElement
    ) -> String {
        for attribute in ["aria-label", "aria-labelledby", "title"] {
            if let value = element.attrs.value(for: attribute), !value.trimmingCharacters(in: .whitespaces).isEmpty {
                return value
            }
        }
        let text = HTMLWalk.text(element.children)
        if !text.isEmpty { return text }
        let alts = HTMLWalk.elements(element.children).compactMap { child -> String? in
            child.tag == .img ? child.attrs.value(for: "alt") : nil
        }
        return alts.joined()
    }

    static func focusable(
        _ element: HTMLElement
    ) -> Bool {
        if let tabindex = element.attrs.value(for: "tabindex"), let value = Int(tabindex) {
            // -1: focusable by script only, not in the tab order (a honeypot)
            return value >= 0
        }
        switch element.tag {
        case .a: return element.attrs.value(for: "href") != nil
        case .button, .select, .textarea: return element.attrs.value(for: "disabled") == nil
        case .input: return element.attrs.value(for: "type") != "hidden" && element.attrs.value(for: "disabled") == nil
        default: return false
        }
    }

    /// `+31 6 23…` and `06 23…` compare equal.
    static func digits(
        _ phone: String
    ) -> String {
        let only = phone.filter(\.isNumber)
        if only.hasPrefix("31") { return "0" + only.dropFirst(2) }
        return only
    }

    static func schemaTypes(
        _ json: Any
    ) -> [String] {
        if let list = json as? [Any] {
            return list.flatMap(schemaTypes)
        }
        guard let object = json as? [String: Any] else { return [] }
        var out: [String] = []
        if let type = object["@type"] as? String { out.append(type) }
        if let types = object["@type"] as? [String] { out += types }
        for (key, value) in object where key != "@context" {
            if value is [Any] || value is [String: Any] {
                out += schemaTypes(value)
            }
        }
        return out
    }

    static func matches(
        _ text: String,
        _ pattern: String
    ) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let range = NSRange(text.startIndex..., in: text)
        return regex.matches(in: text, range: range).compactMap { match in
            guard match.numberOfRanges > 1, let range = Range(match.range(at: 1), in: text) else { return nil }
            return String(text[range])
        }
    }
}
