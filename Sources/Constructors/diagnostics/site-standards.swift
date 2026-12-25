import DSL
import Foundation
import HTML
import Path
import Primitives
import StructuredData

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
        /// Links to follow from the home page (nil: no path).
        public var clickDepth: Int? = nil
        // Optional from here: reports kept from before 2026-12-25 lack them.
        public var h1: String? = nil
        public var canonical: String? = nil
        /// Elements in the rendered page.
        public var elements: Int? = nil
        /// CSS, scripts (JSON-LD included) and SVG written into the page.
        public var inlineStyleBytes: Int? = nil
        public var inlineScriptBytes: Int? = nil
        public var inlineSVGBytes: Int? = nil
        /// Visible text as a share of the HTML's bytes.
        public var textShare: Double? = nil
        /// Pages that link here, and those that do from their content
        /// rather than from a header, footer or menu.
        public var inlinks: Int? = nil
        public var contentInlinks: Int? = nil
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
    static let schemaRequired: Self = "schema.required"
    static let schemaRecommended: Self = "schema.recommended"
    static let schemaIneligible: Self = "schema.ineligible"
    static let schemaNotVisible: Self = "schema.not_visible"
    static let lcpImage: Self = "perf.lcp_image"
    static let lcpPriority: Self = "perf.lcp_priority"
    static let clickDepth: Self = "graph.click_depth"
    static let nearDuplicate: Self = "content.near_duplicate"
    static let similar: Self = "content.similar"
    static let imageDistortion: Self = "img.distortion"
    /// A `data-type` or `data-band` the theme doesn't know: the page and
    /// the theme drifted apart, and the element silently gets no style.
    static let themeVocabulary: Self = "theme.vocabulary"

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
        // 2026-12-06: structured data, the main image, the link graph, duplicates
        .schemaRequired, .schemaRecommended, .schemaIneligible, .schemaNotVisible,
        .lcpImage, .lcpPriority, .clickDepth, .nearDuplicate, .similar, .imageDistortion,
        // 2026-12-18: the theme's vocabulary (text roles, section bands)
        .themeVocabulary,
    ] + integrity + searchContent + searchSite + conversion

    /// Standards that only advise.
    static let advisory: Set<Self> = Set<Self>([
        .titleFrontLoaded, .twitterCard, .headingSkip, .thin, .introLength, .aiGiveaways,
        .emDash, .labelLists, .anchorGeneric, .weakInlinks, .noOutlinks,
        .schemaOrganization, .schemaBreadcrumb, .assetSize,
        .declared, .termHeading, .termIntro, .schemaExpected,
        .schemaRecommended, .lcpPriority, .similar,
    ]).union(integrityAdvisory).union(searchContentAdvisory).union(conversionAdvisory)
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
        /// Leftovers of a chatbot or a template (site-search-content.swift).
        public var residue: [String]
        /// Links from the home page a listed page may sit behind.
        public var clickDepth: Int
        /// Shared 5-word runs (Jaccard) from which pages are near-duplicates,
        /// and from which they are worth a look.
        public var nearDuplicate: Double
        public var similar: Double
        /// The share of the shorter page found in another that makes it a
        /// near-duplicate (a city page inside a service page).
        public var contained: Double
        /// Links the site is paid for (`/naar/<product>`), by path or address;
        /// and parts of an address that only affiliate links have.
        public var paidLinks: Set<String>
        public var paidMarkers: [String]
        /// The conversion checks' limits and lists (site-conversion.swift).
        public var conversion: ConversionThresholds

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
            giveaways: [String] = Thresholds.defaultGiveaways,
            residue: [String] = Thresholds.defaultResidue,
            clickDepth: Int = 3,
            nearDuplicate: Double = 0.9,
            similar: Double = 0.7,
            contained: Double = 0.8,
            paidLinks: Set<String> = [],
            paidMarkers: [String] = Thresholds.defaultPaidMarkers,
            conversion: ConversionThresholds = .standard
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
            self.residue = residue
            self.clickDepth = clickDepth
            self.nearDuplicate = nearDuplicate
            self.similar = similar
            self.contained = contained
            self.paidLinks = paidLinks
            self.paidMarkers = paidMarkers
            self.conversion = conversion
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
        let listed = Set(visible.filter(isListed).map(\.href))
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
        // ids, references and inline sizes, from the same rendering
        var markup: [String: MarkupReading] = [:]
        // the CSS a page carries inline, with the stylesheets below
        var styles: [String] = []
        for (href, document) in documents {
            let bytes = (try? entryByURL[href].map { try tree.uncachedBytes($0) }) ?? Data(document.render().utf8)
            sizes[href] = bytes.count
            let html = String(decoding: bytes, as: UTF8.self)
            let ids = Set(matches(html, #"\s(?:id|name)="([^"]+)""#))
            idsByURL[href] = ids
            markup[href] = MarkupReading(html, ids: ids)
            styles += matches(html, #"<style[^>]*>([\s\S]*?)</style>"#)
        }

        let residue = ResidueSearch(thresholds.residue)

        // links between pages, for click depth
        var links: [String: Set<String>] = [:]
        // the pages that link to each page from their content
        var contentInbound: [String: Set<String>] = [:]
        // the JSON-LD entities of all pages, by @id
        var entities = EntityLedger()
        // 5-word runs of each listed page's main text, for duplicates
        var shingles: [String: Set<Int>] = [:]
        // whether a page shows an image with width and height attributes
        var sizedImages = false

        var metrics: [String: Site.PageMetrics] = [:]
        // the day each article's markup says it changed, by URL
        var markedDays: [String: String] = [:]

        for (href, sealed) in documents {
            guard let page = declared[href] else { continue }
            // one page's elements at a time: all of them at once is most of
            // a large site's build memory
            let document = (try? sealed.unsealed()) ?? sealed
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
            var nodes: [OrderedJSON] = []
            for element in HTMLWalk.elements(document.head) + body.map(\.element)
            where element.tag == .script && element.attrs.value(for: "type") == "application/ld+json" {
                apply(.schemaParse, href)
                let text = element.children.map { node -> String in
                    if let raw = node as? HTMLRaw { return raw.html }
                    if let text = node as? HTMLText { return text.text }
                    return ""
                }.joined()
                let json: OrderedJSON
                do {
                    json = try OrderedJSON.parse(text)
                } catch {
                    report(.schemaParse, href, "a JSON-LD block doesn't parse: \(error)")
                    continue
                }
                nodes += json.typedNodes
            }
            types = nodes.flatMap(\.types)
            markedDays[base + href] = markedDay(nodes)
            entities.add(nodes, on: href)

            // what Google needs per rich result, and what it can't show
            if !nodes.isEmpty {
                apply(.schemaRequired, href)
                apply(.schemaRecommended, href)
                apply(.schemaIneligible, href)
                apply(.schemaNotVisible, href)
            }
            var reportedSchema: Set<String> = []
            for node in nodes {
                for feature in RichResult.features(for: node) {
                    if !feature.isEligible {
                        // a review snippet for one's own or borrowed reviews
                        // is ignored and can draw a manual action
                        if feature.feature == "Review snippet", reportedSchema.insert("ineligible|" + feature.type).inserted {
                            report(.schemaIneligible, href, "\(feature.type): \(feature.eligibility)")
                        }
                        continue
                    }
                    for issue in feature.issues(node) where reportedSchema.insert(feature.type + "|" + issue.property).inserted {
                        report(issue.level == .required ? .schemaRequired : .schemaRecommended, href, "\(feature.type) (\(feature.feature)) has no \(issue.property)")
                    }
                }
            }
            // marked-up values the visitor can read on the page
            if !nodes.isEmpty {
                let visibleText = Self.visibleText(body)
                for missing in Self.invisible(nodes, in: visibleText) where reportedSchema.insert("visible|" + missing).inserted {
                    report(.schemaNotVisible, href, missing)
                }
            }
            if page.path.isEmpty {
                apply(.schemaOrganization, href)
                if !types.contains(where: { $0.contains("Organization") || $0.contains("LocalBusiness") || $0.contains("ProfessionalService") }) {
                    report(.schemaOrganization, href, "no Organization or LocalBusiness on the home page")
                }
            }
            if isListed, page.path.isEmpty {
                apply(.schemaWebsite, href)
                let sites = nodes.filter { $0.types.contains("WebSite") }
                if sites.isEmpty {
                    report(.schemaWebsite, href, "no WebSite on the home page")
                } else if !sites.contains(where: { $0["name"]?.scalarText != nil && $0["url"]?.scalarText != nil }) {
                    report(.schemaWebsite, href, "the WebSite has no name or no url")
                }
            }
            if isListed, navigation.trail(to: page).count >= 2 {
                apply(.schemaBreadcrumb, href)
                if !types.contains("BreadcrumbList") {
                    report(.schemaBreadcrumb, href, "nested in the menu but no BreadcrumbList")
                }
            }

            // generated content, authorship, dates, previews
            // (site-search-content.swift)
            searchContent(
                href: href,
                isListed: isListed,
                content: document.body,
                head: head,
                body: body,
                nodes: nodes,
                base: base,
                residue: residue,
                isServed: { served.contains($0) || entryByURL[$0] != nil },
                environment: environment,
                report: report,
                apply: apply
            )

            // the main image: the first image in the main content before its
            // first h2 is the likely largest paint; it loads eagerly and first
            if isListed {
                let opening = shown.filter(\.inMain).prefix { $0.element.tag != .h2 }
                if let hero = opening.first(where: { $0.element.tag == .img }) {
                    let source = hero.element.attrs.value(for: "src").map(shortURL) ?? "an image"
                    apply(.lcpImage, href)
                    if hero.element.attrs.value(for: "loading") == "lazy" {
                        report(.lcpImage, href, "\(source) opens the page but loads lazily")
                    }
                    apply(.lcpPriority, href)
                    if hero.element.attrs.value(for: "fetchpriority") != "high" {
                        report(.lcpPriority, href, "\(source) opens the page without fetchpriority=\"high\"")
                    }
                }
            }
            if shown.contains(where: { $0.element.tag == .img && $0.element.attrs.value(for: "width") != nil && $0.element.attrs.value(for: "height") != nil }) {
                sizedImages = true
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
                if let first = outline.first, first > 1 {
                    report(.headingSkip, href, "the outline starts at h\(first), not h1")
                } else if let skip = zip(outline, outline.dropFirst()).first(where: { $1 > $0 + 1 }) {
                    report(.headingSkip, href, "h\(skip.0) is followed by h\(skip.1)")
                }
            }

            // the theme's vocabulary: every role and band one the theme styles
            apply(.themeVocabulary, href)
            let roles = Set(Theme.Tokens.Role.allCases.map(\.rawValue))
            let bands = Set(Theme.Tokens.Sections.Band.allCases.map(\.rawValue))
            var unknown: [String] = []
            for item in body {
                if let role = item.element.attrs.value(for: "data-type"), !roles.contains(role) {
                    unknown.append("data-type=\"\(role)\" on <\(item.element.tag)>")
                }
                if let band = item.element.attrs.value(for: "data-band"), !bands.contains(band) {
                    unknown.append("data-band=\"\(band)\" on <\(item.element.tag)>")
                }
            }
            for entry in Set(unknown).sorted() {
                report(.themeVocabulary, href, entry)
            }

            // content: the main text
            let main = body.first { $0.element.tag == .main }?.element
            let words = Self.words(main.map { mainText($0.children, stopAtH2: false) } ?? "")
            let intro = Self.words(main.map { mainText($0.children, stopAtH2: true) } ?? "")
            let text = (main.map { mainText($0.children, stopAtH2: false) } ?? "").lowercased()
            if isListed {
                shingles[href] = Self.shingles(words)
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

            // the markup: ids, references, text that shows its source
            apply(.duplicateID, href)
            apply(.danglingReference, href)
            apply(.unrendered, href)
            let reading = markup[href]
            if let duplicates = reading?.duplicateIDs, !duplicates.isEmpty {
                report(.duplicateID, href, "\(duplicates.count) id\(duplicates.count == 1 ? "" : "s") on more than one element: \(duplicates.prefix(4).joined(separator: ", "))")
            }
            if let dangling = reading?.dangling, !dangling.isEmpty {
                report(.danglingReference, href, "no element for \(dangling.prefix(4).joined(separator: ", "))")
            }
            let unrendered = unrenderedText(document.body)
            if !unrendered.isEmpty {
                report(.unrendered, href, "shown as text: \(unrendered.prefix(4).joined(separator: " · "))")
            }

            // links
            var insecureLinks: [String] = []
            var paid = 0
            var unmarked: [String] = []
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
                    links[href, default: []].insert(strip(raw))
                    if !located.chrome, !located.hidden {
                        contentInbound[strip(raw), default: []].insert(href)
                    }
                }
                if raw.hasPrefix("http://") {
                    insecureLinks.append(raw)
                }
                if isPaid(raw, thresholds: thresholds) {
                    paid += 1
                    let relations = (located.element.attrs.value(for: "rel") ?? "").lowercased().split(separator: " ")
                    if !relations.contains("sponsored"), !relations.contains("nofollow") {
                        unmarked.append(raw)
                    }
                }
            }
            apply(.externalInsecure, href)
            if !insecureLinks.isEmpty {
                report(.externalInsecure, href, "\(insecureLinks.count) link\(insecureLinks.count == 1 ? "" : "s") over http: \(insecureLinks.prefix(3).map(shortURL).joined(separator: ", "))")
            }
            if paid > 0 {
                apply(.sponsoredLink, href)
                if !unmarked.isEmpty {
                    report(.sponsoredLink, href, "\(unmarked.count) of \(paid) paid links without rel=\"sponsored\": \(unmarked.prefix(3).map(shortURL).joined(separator: ", "))")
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
                schemaTypes: Array(Set(types)).sorted(),
                h1: shown.first { $0.element.tag == .h1 }.map { HTMLWalk.text($0.element.children) },
                canonical: canonical,
                elements: reading?.elements,
                inlineStyleBytes: reading?.inlineStyleBytes,
                inlineScriptBytes: reading?.inlineScriptBytes,
                inlineSVGBytes: reading?.inlineSVGBytes,
                textShare: htmlBytes == 0 ? nil : (Double(visibleText(body).utf8.count) / Double(htmlBytes) * 1000).rounded() / 1000
            )
        }

        // pages that only menus and footers link to; one that nothing links
        // to is graph.orphan's
        for href in metrics.keys.sorted() {
            let all = inbound[href, default: 0]
            let content = contentInbound[href]?.count ?? 0
            metrics[href]?.inlinks = all
            metrics[href]?.contentInlinks = content
            guard listed.contains(href), href != "/" else { continue }
            apply(.chromeOnly, href)
            if all > 0, content == 0 {
                report(.chromeOnly, href, "\(all) page\(all == 1 ? "" : "s") link\(all == 1 ? "s" : "") here, none from its content")
            }
        }

        // one @id, one entity
        if !entities.isEmpty {
            applySite(.entityConsistent)
            for problem in entities.problems(base: base) {
                report(.entityConsistent, nil, problem)
            }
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

        // click depth: links followed from the home page
        if links["/"] != nil || declared["/"] != nil {
            var depth: [String: Int] = ["/": 0]
            var queue = ["/"]
            while !queue.isEmpty {
                let current = queue.removeFirst()
                for target in links[current, default: []].sorted() where depth[target] == nil {
                    depth[target] = depth[current]! + 1
                    queue.append(target)
                }
            }
            for href in listed.sorted() {
                apply(.clickDepth, href)
                metrics[href]?.clickDepth = depth[href]
                if let found = depth[href] {
                    if found > thresholds.clickDepth {
                        report(.clickDepth, href, "\(found) clicks from the home page (\(thresholds.clickDepth) at most)")
                    }
                } else if href != "/" {
                    report(.clickDepth, href, "no path of links from the home page")
                }
            }
        }

        // near-duplicates: shared 5-word runs between listed pages
        let compared = shingles.filter { $0.value.count >= 20 }.sorted { $0.key < $1.key }
        for (index, (a, runsA)) in compared.enumerated() {
            apply(.nearDuplicate, a)
            apply(.similar, a)
            for (b, runsB) in compared.dropFirst(index + 1) {
                let shared = runsA.intersection(runsB).count
                guard shared > 0 else { continue }
                let jaccard = Double(shared) / Double(runsA.union(runsB).count)
                let contained = Double(shared) / Double(min(runsA.count, runsB.count))
                let percent = Int((jaccard * 100).rounded())
                // a page inside another counts when it has text of its own: an
                // index that lists its children is meant to repeat them
                let shorterHref = runsA.count <= runsB.count ? a : b
                let listsOthers = [Site.Page.Kind.hub, .home].contains(declared[shorterHref]?.kind ?? .article) || shorterHref == "/"
                let containedCounts = min(runsA.count, runsB.count) >= 100 && !listsOthers
                if jaccard >= thresholds.nearDuplicate || (containedCounts && contained >= thresholds.contained) {
                    let shorter = runsA.count <= runsB.count ? a : b
                    report(.nearDuplicate, shorter, "\(Int((contained * 100).rounded()))% of its text is also on \(shorter == a ? b : a) (\(percent)% alike)")
                } else if jaccard >= thresholds.similar {
                    report(.similar, b, "\(percent)% alike with \(a)")
                }
            }
        }

        // images with width and height take their CSS size: a rule that sets
        // an image's width must let its height follow (`height: auto`)
        if sizedImages {
            applySite(.imageDistortion)
            for entry in tree.entries where entry.path.rendered(asRootPath: true).hasSuffix(".css") {
                if let bytes = try? tree.uncachedBytes(entry) {
                    styles.append(String(decoding: bytes, as: UTF8.self))
                }
            }
            if !styles.contains(where: { !matches($0, #"(?i)(img[^{}]*)\{[^}]*height\s*:\s*auto"#).isEmpty }) {
                report(.imageDistortion, nil, "images carry width and height but no CSS rule gives an img height: auto; a CSS width will stretch them")
            }
        }

        // the site's revisions
        if !revisions.isEmpty {
            applySite(.revisionsValid)
            applySite(.revisionsPending)
            for problem in revisions.problems(pages: pages) {
                report(.revisionsValid, nil, problem)
            }
            for entry in revisions.pending {
                let places = entry.revision.targets.map { $0.page?.href ?? "the site" }.joined(separator: ", ")
                report(.revisionsPending, nil, "not live yet: \"\(entry.revision.text)\" (\(places)\(entry.release.map { ", release \($0)" } ?? ""))")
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
                let expected = Set(visible.filter(isListed).map { base + $0.href })
                for missing in expected.subtracting(locations).sorted() {
                    report(.sitemapConsistency, nil, "\(missing) is listed but not in the sitemap")
                }
                for extra in locations.subtracting(expected).sorted() {
                    report(.sitemapConsistency, nil, "\(extra) is in the sitemap but not a listed page")
                }
                applySite(.sitemapDates)
                for problem in sitemapDateProblems(sitemap, marked: markedDays) {
                    report(.sitemapDates, nil, problem)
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

    /// The text a visitor can read, with the targets of tel: and mailto:
    /// links: lowercased, spaces collapsed.
    static func visibleText(
        _ body: [Located]
    ) -> String {
        var parts: [String] = []
        for located in body where !located.hidden {
            let element = located.element
            if [.script, .style, .template, .noscript].contains(element.tag) { continue }
            for child in element.children {
                if let text = child as? HTMLText { parts.append(text.text) }
                if let raw = child as? HTMLRaw, ![.script, .style].contains(element.tag) {
                    parts.append(raw.html.replacingOccurrences(of: #"<[^>]+>"#, with: " ", options: .regularExpression))
                }
            }
            if element.tag == .a, let raw = element.attrs.value(for: "href"), raw.hasPrefix("tel:") || raw.hasPrefix("mailto:") {
                parts.append(String(raw.drop { $0 != ":" }.dropFirst()))
            }
        }
        return normalized(parts.joined(separator: " "))
    }

    static func normalized(
        _ text: String
    ) -> String {
        text.lowercased()
            .replacingOccurrences(of: "\u{a0}", with: " ")
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
    }

    /// The marked-up values among `nodes` that `text` (from
    /// `visibleText`) doesn't show: names of services and offers, prices,
    /// phone, email, street and postcode, ratings. Google asks markup to
    /// match what a visitor sees.
    static func invisible(
        _ nodes: [OrderedJSON],
        in text: String
    ) -> [String] {
        let compact = text.filter { !" -().".contains($0) }
        let phoneDigits = digits(text.replacingOccurrences(of: "+31", with: " 0"))
        var out: [String] = []
        func string(_ node: OrderedJSON, _ key: String) -> String? {
            node[key]?.scalarText.flatMap { $0.isEmpty ? nil : $0 }
        }
        // what an organization offers is a fact about the business, not
        // about the page it is on: its contact details count, its catalog's
        // names and prices don't
        let catalog = Set(nodes.filter { node in
            node.types.contains { $0.contains("Organization") || $0.contains("LocalBusiness") }
        }.flatMap { $0.typedNodes.dropFirst() }.map { $0.rendered(pretty: false) })
        for node in nodes {
            let types = node.types
            let label = types.first ?? "node"
            let inCatalog = catalog.contains(node.rendered(pretty: false))
            if !inCatalog, types.contains(where: { ["Service", "Offer", "Product"].contains($0) }), let name = string(node, "name"),
               !text.contains(normalized(name)) {
                out.append("\(label) name \"\(name)\" isn't on the page")
            }
            if !inCatalog, let price = string(node, "price") {
                let dutch = Self.dutchPrice(price)
                if !["€ " + dutch, "€" + dutch, dutch + " euro", "€ " + dutch + ",-"].contains(where: text.contains) {
                    out.append("\(label) price \(price) isn't on the page (as € \(dutch))")
                }
            }
            if let phone = string(node, "telephone"), !phoneDigits.contains(digits(phone)) {
                out.append("telephone \(phone) isn't on the page")
            }
            if let email = string(node, "email"), !text.contains(email.lowercased()) {
                out.append("email \(email) isn't on the page")
            }
            if types.contains("PostalAddress") {
                if let street = string(node, "streetAddress"), !text.contains(normalized(street)) {
                    out.append("street \(street) isn't on the page")
                }
                if let code = string(node, "postalCode"), !compact.contains(code.lowercased().filter { $0 != " " }) {
                    out.append("postcode \(code) isn't on the page")
                }
            }
            // hours are a contact detail too: `09:00` shows as 9:00, 09:00,
            // 9.00 or 09.00
            if types.contains("OpeningHoursSpecification") {
                for key in ["opens", "closes"] {
                    guard let time = string(node, key) else { continue }
                    let short = time.hasPrefix("0") ? String(time.dropFirst()) : time
                    let forms = [time, short] + [time, short].map { $0.replacingOccurrences(of: ":", with: ".") }
                    if !forms.contains(where: text.contains) {
                        out.append("\(key) \(time) isn't on the page")
                    }
                }
            }
            if types.contains("AggregateRating") || types.contains("Rating"), let value = string(node, "ratingValue"),
               !text.contains(value) && !text.contains(value.replacingOccurrences(of: ".", with: ",")) {
                out.append("rating \(value) isn't on the page")
            }
        }
        return out
    }

    /// `invisible` for one JSON-LD block and a page's text (as a visitor
    /// reads it, any case): what tests feed it.
    @_spi(Testing)
    public static func invisibleValues(
        jsonLD: String,
        text: String
    ) -> [String] {
        guard let json = try? OrderedJSON.parse(jsonLD) else { return ["unparsed"] }
        return invisible(json.typedNodes, in: normalized(text))
    }

    /// How alike two texts are by their 5-word runs: (Jaccard, share of the
    /// shorter found in the longer).
    @_spi(Testing)
    public static func likeness(
        _ a: String,
        _ b: String
    ) -> (jaccard: Double, contained: Double) {
        let runsA = shingles(words(a))
        let runsB = shingles(words(b))
        let shared = Double(runsA.intersection(runsB).count)
        guard !runsA.isEmpty, !runsB.isEmpty else { return (0, 0) }
        return (shared / Double(runsA.union(runsB).count), shared / Double(min(runsA.count, runsB.count)))
    }

    /// `525` → `525`, `52.5` → `52,50`.
    static func dutchPrice(
        _ price: String
    ) -> String {
        guard let dot = price.firstIndex(of: ".") else { return price }
        let fraction = price[price.index(after: dot)...]
        return price[..<dot] + "," + (fraction.count == 1 ? fraction + "0" : fraction)
    }

    /// Hashed runs of five words (lowercased).
    static func shingles(
        _ words: [Substring]
    ) -> Set<Int> {
        let lower = words.map { $0.lowercased() }
        guard lower.count >= 5 else { return [] }
        var out: Set<Int> = []
        for start in 0...(lower.count - 5) {
            out.insert(lower[start..<start + 5].joined(separator: " ").hashValue)
        }
        return out
    }

    /// `+31 6 23…` and `06 23…` compare equal.
    static func digits(
        _ phone: String
    ) -> String {
        let only = phone.filter(\.isNumber)
        if only.hasPrefix("31") { return "0" + only.dropFirst(2) }
        return only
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
