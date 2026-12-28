import Foundation
import HTML
import Path
import Primitives

public extension Site {
    /// One finding of the site diagnostics: a rule, how serious it is in this
    /// build, where, and what is wrong. Deterministic: the same site and
    /// build always give the same findings, in the same order.
    struct Diagnostic:
        Sendable,
        Hashable,
        Codable,
        CustomStringConvertible
    {
        public let rule: DiagnosticRule
        public let severity: DiagnosticSeverity
        /// The page the finding is about (its href), when it is about one.
        public let page: String?
        public let message: String

        public init(
            rule: DiagnosticRule,
            severity: DiagnosticSeverity,
            page: String?,
            message: String
        ) {
            self.rule = rule
            self.severity = severity
            self.page = page
            self.message = message
        }

        public var description: String {
            "\(severity.rawValue) \(rule.rawValue)\(page.map { " \($0)" } ?? ""): \(message)"
        }
    }

    enum DiagnosticSeverity:
        String,
        Sendable,
        Hashable,
        Codable,
        Comparable,
        CaseIterable
    {
        case notice
        case warning
        case error

        public static func < (lhs: Self, rhs: Self) -> Bool {
            allCases.firstIndex(of: lhs)! < allCases.firstIndex(of: rhs)!
        }
    }

    /// A stable rule identifier (`meta.duplicate_title`), so findings can be
    /// compared between builds and exceptions can name them.
    struct DiagnosticRule:
        StringIdentifier
    {
        public let rawValue: String

        public init(rawValue: String) {
            self.rawValue = rawValue
        }

        /// Two indexable pages render the same `<title>`.
        public static let duplicateTitle: Self = "meta.duplicate_title"
        /// Two indexable pages render the same meta description.
        public static let duplicateDescription: Self = "meta.duplicate_description"
        /// A listed page declares no summary (empty meta description, bare
        /// `llms.txt` line).
        public static let missingSummary: Self = "meta.missing_summary"
        /// A page doesn't have exactly one `<h1>`.
        public static let headingOne: Self = "content.h1"
        /// A listed page that no other page in the build links to.
        public static let orphan: Self = "graph.orphan"
        /// A link to a declared page that this build leaves out (its audience).
        public static let unreachableInBuild: Self = "graph.unreachable_in_build"
        /// A link to a path on this site that nothing answers.
        public static let brokenLink: Self = "link.broken"
        /// A link to another spelling of a page (`/contact` for
        /// `/contact.html`): it costs a redirect.
        public static let redirectedLink: Self = "link.redirected"
        /// An asset named only in scripts, never by HTML or CSS: once the
        /// tree is content-addressed it is still loaded at its plain path,
        /// which revalidates (`ArtifactContentAddressingReport.scriptOnly`).
        public static let scriptOnlyAsset: Self = "asset.script_only"
        /// A page's Markdown alternate has nothing but headings: its content
        /// is a form or a script-filled widget without a content form.
        public static let emptyMarkdown: Self = "markdown.empty"
        /// A navigation delta that can't apply: it names a page that is
        /// unlisted, internal, excluded or not the site's, or it would
        /// make a cycle.
        public static let navigationInvalid: Self = "nav.invalid"
        /// A navigation delta that no longer changes anything.
        public static let navigationStale: Self = "nav.stale"
        /// The inspector (`/_build/`, its panel) in a build without
        /// `.inspection`: it would show hidden pages to the public.
        public static let buildLeak: Self = "build.leak"
        /// An indexed build of a public site that names an address only our
        /// network or machine can open (`https://….lan`, `/Users/…`).
        public static let internalHost: Self = "build.internal_host"
        /// An indexed build with an `UnpublishedNode` on a page: an editor's
        /// note or an open question the public would read.
        public static let unpublishedNode: Self = "build.unpublished_node"
    }

    /// Per-site diagnostics settings: severities that differ from the
    /// defaults, and exceptions with their reasons.
    struct Diagnostics:
        Sendable
    {
        /// A declared exception: `rule` doesn't apply to `pages` (hrefs),
        /// for `reason`. An exception whose rule no longer fires is reported
        /// itself (`diagnostics.stale_exception`).
        public struct Exception:
            Sendable,
            Hashable
        {
            public let rule: DiagnosticRule
            public let pages: Set<String>
            public let reason: String

            public init(
                _ rule: DiagnosticRule,
                pages: Set<String>,
                because reason: String
            ) {
                self.rule = rule
                self.pages = pages
                self.reason = reason
            }
        }

        public var exceptions: [Exception]
        /// The standards' limits for this site.
        public var thresholds: Site.Thresholds
        /// Severity overrides per rule; `.indexed` builds raise
        /// `escalatedWhenIndexed` to errors.
        public var severities: [DiagnosticRule: DiagnosticSeverity]
        public var escalatedWhenIndexed: Set<DiagnosticRule>

        public init(
            exceptions: [Exception] = [],
            severities: [DiagnosticRule: DiagnosticSeverity] = [:],
            escalatedWhenIndexed: Set<DiagnosticRule> = [.duplicateTitle, .unreachableInBuild],
            thresholds: Site.Thresholds = .standard
        ) {
            self.exceptions = exceptions
            self.thresholds = thresholds
            self.severities = severities
            self.escalatedWhenIndexed = escalatedWhenIndexed
        }

        public static let `default` = Diagnostics()

        static let defaults: [DiagnosticRule: DiagnosticSeverity] = [
            .duplicateTitle: .warning,
            .duplicateDescription: .warning,
            .missingSummary: .warning,
            .headingOne: .warning,
            .orphan: .warning,
            .unreachableInBuild: .error,
            .brokenLink: .warning,
            .redirectedLink: .warning,
            .scriptOnlyAsset: .notice,
            .navigationInvalid: .error,
            .navigationStale: .notice,
            .buildLeak: .error,
            .internalHost: .error,
            .unpublishedNode: .error,
        ]

        /// Whether this site made any standard an error in `environment`'s
        /// build: then the build gate runs the standards too.
        public func promotesStandards(
            in environment: BuildEnvironment
        ) -> Bool {
            DiagnosticRule.standards.contains { severity(of: $0, in: environment) == .error }
        }

        func severity(
            of rule: DiagnosticRule,
            in environment: BuildEnvironment
        ) -> DiagnosticSeverity {
            if environment.has(.indexed), escalatedWhenIndexed.contains(rule) {
                return .error
            }
            return severities[rule]
                ?? Self.defaults[rule]
                ?? (Site.DiagnosticRule.advisory.contains(rule) ? .notice : .warning)
        }
    }

    /// Diagnostics found errors; the build fails.
    struct DiagnosticsFailure:
        Error,
        Sendable,
        CustomStringConvertible
    {
        public let host: String
        public let findings: [Diagnostic]

        public var description: String {
            "\(host): \(findings.filter { $0.severity == .error }.count) diagnostics errors\n"
                + findings.filter { $0.severity == .error }.map { "  \($0)" }.joined(separator: "\n")
        }
    }
}

public extension Site.DiagnosticRule {
    /// A declared exception whose rule no longer fires on its pages.
    static let staleException: Self = "diagnostics.stale_exception"
}

public extension Site.DiagnosticRule {
    /// Every rule the diagnostics run, in report order: the checks a build
    /// passes or fails (the inspector counts passes against these).
    static let catalog: [Self] = [
        .buildLeak,
        .internalHost,
        .unpublishedNode,
        .unreachableInBuild,
        .brokenLink,
        .redirectedLink,
        .orphan,
        .duplicateTitle,
        .duplicateDescription,
        .missingSummary,
        .headingOne,
        .emptyMarkdown,
        .navigationInvalid,
        .navigationStale,
        .scriptOnlyAsset,
        .staleException,
    ] + standards

    /// What the rule checks, in one line.
    var explanation: String {
        switch self {
        case .buildLeak: return "The inspector stays out of builds without .inspection"
        case .internalHost: return "No public page names an address on our own network or machine"
        case .unpublishedNode: return "No public page carries an editor's note"
        case .unreachableInBuild: return "No link points at a declared page this build leaves out"
        case .brokenLink: return "Every link to this site reaches something the build serves"
        case .redirectedLink: return "Links use a page's canonical spelling (no redirect)"
        case .orphan: return "Every listed page is linked from another page"
        case .duplicateTitle: return "Indexable pages have distinct titles"
        case .duplicateDescription: return "Indexable pages have distinct descriptions"
        case .missingSummary: return "Listed pages declare a summary (meta description)"
        case .headingOne: return "Each page has exactly one h1"
        case .emptyMarkdown: return "Each Markdown alternate has content beyond headings"
        case .navigationInvalid: return "Navigation deltas name pages that can be in the menu"
        case .navigationStale: return "Every navigation delta still changes something"
        case .scriptOnlyAsset: return "Assets are referenced by HTML or CSS, not only by scripts"
        case .staleException: return "Every declared exception still applies"
        case .titleLength: return "Titles are 30–65 characters"
        case .titleFrontLoaded: return "Titles lead with the subject, not the brand"
        case .multipleTags: return "One <title> and one meta description per page"
        case .descriptionLength: return "Meta descriptions are 70–160 characters"
        case .viewport: return "Pages declare a viewport"
        case .canonicalSelf: return "Each listed page has one canonical link to itself"
        case .sitemapConsistency: return "The sitemap lists exactly the listed pages (indexed builds)"
        case .robotsConsistency: return "robots.txt allows crawling only in indexed builds"
        case .openGraph: return "Open Graph title, description, image, url and type are set"
        case .openGraphURL: return "og:url is the canonical URL"
        case .twitterCard: return "A twitter:card is set"
        case .headingSkip: return "The visible outline starts at h1 and skips no level"
        case .thin: return "Listed pages have 300 or more words of content"
        case .introLength: return "The intro before the first h2 is 80 words at most"
        case .aiGiveaways: return "No stock phrases of machine-written text"
        case .emDash: return "No em dashes in the main content"
        case .labelLists: return "Lists don't open every item with a bold \"Label:\""
        case .fragment: return "Links to #anchors find their element"
        case .anchorGeneric: return "Link text says where it goes (no \"lees meer\")"
        case .assetBroken: return "Images, stylesheets and scripts a page names are served"
        case .insecure: return "No resource is loaded over http"
        case .weakInlinks: return "Listed pages are linked from more than one page"
        case .noOutlinks: return "Listed pages link on to other pages"
        case .schemaParse: return "Every JSON-LD block parses"
        case .schemaOrganization: return "The home page describes the organization"
        case .schemaBreadcrumb: return "Nested pages carry a BreadcrumbList"
        case .imageAlt: return "Images have alt text (empty when decorative)"
        case .imageDimensions: return "Images declare width and height"
        case .htmlSize: return "HTML stays under the 2 MB crawl limit"
        case .pageWeight: return "A page with its assets stays under 3 MB"
        case .scriptBlocking: return "No render-blocking scripts in <head>"
        case .assetSize: return "Stylesheets under 150 KB, scripts under 300 KB"
        case .lang: return "<html> declares its language"
        case .singleMain: return "Each page has one <main>"
        case .controlName: return "Buttons and links have an accessible name"
        case .formLabel: return "Form fields have a label"
        case .tabindex: return "No positive tabindex"
        case .ariaHiddenFocusable: return "Nothing focusable is aria-hidden"
        case .napConsistent: return "Phone links match the declared phone number"
        case .declared: return "Listed pages declare their kind and target terms"
        case .termTitle: return "The primary term is in the title"
        case .termHeading: return "A declared term is in the h1"
        case .termIntro: return "A declared term is in the first 100 words"
        case .termCannibalization: return "No two pages share a primary term"
        case .schemaExpected: return "Pages carry the structured data their kind expects"
        case .schemaRequired: return "Structured data has what Google requires for its rich result"
        case .schemaRecommended: return "Structured data has what Google recommends for its rich result"
        case .schemaIneligible: return "No review markup Google can't show (own or borrowed reviews)"
        case .schemaNotVisible: return "Marked-up names, prices and contact details are on the page"
        case .lcpImage: return "The image that opens a page doesn't load lazily"
        case .lcpPriority: return "The image that opens a page has fetchpriority=\"high\""
        case .clickDepth: return "Listed pages are 3 clicks or fewer from the home page"
        case .nearDuplicate: return "No listed page repeats most of another's text"
        case .similar: return "Listed pages that share much of their text, worth a look"
        case .imageDistortion: return "Images with width and height get height: auto in CSS"
        case .themeVocabulary: return "Text roles (data-type) and section bands (data-band) are ones the theme knows"
        case .regressRemoved: return "No listed page disappears between builds"
        case .regressNoindex: return "No listed page turns noindex between builds"
        case .regressWords: return "No page loses a third of its text between builds"
        case .regressSchema: return "No page loses structured data between builds"
        case .regressTitle: return "No title loses the page's primary term between builds"
        case .regressHeading: return "No h1 disappears or loses the page's primary term between builds"
        case .regressDescription: return "No meta description disappears between builds"
        case .regressCanonical: return "No page changes its canonical URL between builds"
        case .regressWeight: return "No page loads a quarter more between builds"
        default: return integrityExplanation ?? searchContentExplanation ?? conversionExplanation ?? rawValue
        }
    }
}

public extension Site.Declaring {
    /// The site's diagnostics settings: `.default` unless the site declares
    /// its own (exceptions with reasons, severities).
    static var diagnostics: Site.Diagnostics {
        .default
    }

    /// The diagnostics for `environment`'s build of this site: a
    /// deterministic pass over the declaration and the built tree, no
    /// network. `settings` defaults to the site's own.
    static func diagnose(
        _ tree: ArtifactTree,
        in environment: BuildEnvironment,
        settings: Site.Diagnostics? = nil,
        standards: Bool = true
    ) -> [Site.Diagnostic] {
        evaluate(tree, in: environment, settings: settings, standards: standards).findings
    }

    /// The diagnostics with what each check ran on (for passes) and the
    /// pages' measurements: the inspector's report.
    /// `standards: false` runs the build rules only (the gate a build
    /// passes); the standards are advisory and cost a render of every page,
    /// so builds leave them to the inspector and `sites check`.
    static func evaluate(
        _ tree: ArtifactTree,
        in environment: BuildEnvironment,
        settings: Site.Diagnostics? = nil,
        standards runStandards: Bool = true
    ) -> Site.Evaluation {
        let settings = settings ?? diagnostics
        let visible = pages(in: environment)
        let declared = Dictionary(pages.map { ($0.href, $0) }, uniquingKeysWith: { first, _ in first })
        let visibleHrefs = Set(visible.map(\.href))

        // what the build answers: one URL per file, `<dir>/` for directory indexes
        var served: Set<String> = []
        var documents: [(href: String, document: HTMLDocument)] = []
        for entry in tree.entries {
            let path = entry.path.rendered(asRootPath: true)
            let index = "index.html"
            let url = path.hasSuffix("/" + index) ? String(path.dropLast(index.count)) : path
            served.insert(url)
            if case .document(let document) = entry.artifact {
                documents.append((url, document))
            }
        }
        documents.sort { $0.href < $1.href }

        func redirectTarget(_ href: String) -> String? {
            if href.hasSuffix("/index.html") || href == "/index.html" {
                let target = String(href.dropLast("index.html".count))
                return served.contains(target) ? target : nil
            }
            if served.contains(href + "/") { return href + "/" }
            if served.contains(href + ".html") { return href + ".html" }
            return nil
        }

        var findings: [Site.Diagnostic] = []
        func report(_ rule: Site.DiagnosticRule, _ page: String?, _ message: String) {
            findings.append(
                .init(rule: rule, severity: settings.severity(of: rule, in: environment), page: page, message: message)
            )
        }

        // what each check ran on: pages, or the site as a whole
        var applied: [Site.DiagnosticRule: Set<String>] = [:]
        var siteChecks: Set<Site.DiagnosticRule> = []
        func apply(_ rule: Site.DiagnosticRule, _ page: String) {
            applied[rule, default: []].insert(page)
        }
        func applySite(_ rule: Site.DiagnosticRule) {
            siteChecks.insert(rule)
        }

        let indexable = documents.filter { entry in
            guard let page = declared[entry.href] else { return false }
            return environment.has(.indexed) && isListed(page)
        }

        // titles and descriptions
        for entry in indexable {
            apply(.duplicateTitle, entry.href)
            apply(.duplicateDescription, entry.href)
        }
        let readings = documents.map { entry in
            (href: entry.href, head: HeadReading(entry.document))
        }
        let indexableHrefs = Set(indexable.map(\.href))

        for (rule, value) in [(Site.DiagnosticRule.duplicateTitle, \HeadReading.title), (.duplicateDescription, \HeadReading.description)] {
            var byValue: [String: [String]] = [:]
            for reading in readings where indexableHrefs.contains(reading.href) {
                if let text = reading.head[keyPath: value], !text.isEmpty {
                    byValue[text, default: []].append(reading.href)
                }
            }
            for (text, hrefs) in byValue.sorted(by: { $0.key < $1.key }) where hrefs.count > 1 {
                for href in hrefs.sorted() {
                    report(rule, href, "\"\(text)\" also on \(hrefs.sorted().filter { $0 != href }.joined(separator: ", "))")
                }
            }
        }

        // declaration
        for page in visible where isListed(page) {
            apply(.missingSummary, page.href)
            if (page.summary ?? "").isEmpty {
                report(.missingSummary, page.href, "listed page without a summary")
            }
        }

        // content and links
        var inbound: [String: Int] = [:]
        var inspectorPages: [String] = []
        // a site on our own network may name its neighbours
        let isPublic = environment.has(.indexed) && !host.hasSuffix(".lan")
        for (href, document) in documents {
            let body = BodyReading(document.body)
            if body.hasInspector {
                inspectorPages.append(href)
            }

            if isPublic {
                apply(.internalHost, href)
                var addresses = body.internalAddresses
                for element in HTMLWalk.elements(document.head) {
                    addresses += InternalAddress.attributes.compactMap { element.attrs.value(for: $0) }.filter(InternalAddress.matches)
                }
                for address in Set(addresses).sorted() {
                    report(.internalHost, href, "names \(address)")
                }
            }

            // on any host: an indexed build is one people get
            if environment.has(.indexed) {
                apply(.unpublishedNode, href)
                for note in body.pending {
                    report(.unpublishedNode, href, "still open: \(note)")
                }
            }

            let headings = body.headings
            if declared[href] != nil {
                apply(.headingOne, href)
                apply(.unreachableInBuild, href)
                apply(.brokenLink, href)
                apply(.redirectedLink, href)
                if headings != 1 {
                    report(.headingOne, href, "\(headings) <h1> elements")
                }
            }

            var seenTargets: Set<String> = []
            for target in body.links {
                if served.contains(target) {
                    if target != href, seenTargets.insert(target).inserted {
                        inbound[target, default: 0] += 1
                    }
                } else if let canonical = redirectTarget(target) {
                    report(.redirectedLink, href, "links to \(target), which redirects to \(canonical)")
                    if canonical != href, seenTargets.insert(canonical).inserted {
                        inbound[canonical, default: 0] += 1
                    }
                } else if declared[target] != nil, !visibleHrefs.contains(target) {
                    report(.unreachableInBuild, href, "links to \(target), which this build leaves out")
                } else {
                    report(.brokenLink, href, "links to \(target), which nothing answers")
                }
            }
        }

        for page in visible where isListed(page) && !page.path.isEmpty {
            apply(.orphan, page.href)
            if inbound[page.href, default: 0] == 0 {
                report(.orphan, page.href, "no other page in this build links here")
            }
        }

        // navigation deltas
        applySite(.navigationInvalid)
        applySite(.navigationStale)
        for issue in navigationTree(in: environment).issues {
            switch issue.kind {
            case .invalid: report(.navigationInvalid, issue.page, issue.message)
            case .stale: report(.navigationStale, issue.page, issue.message)
            }
        }

        // the inspector only where the build has it
        applySite(.buildLeak)
        if !environment.has(.inspection) {
            let root = Site.Inspection.root + "/"
            for entry in tree.entries where entry.path.rendered(asRootPath: false).hasPrefix(root) {
                report(.buildLeak, nil, "\(entry.path.rendered(asRootPath: true)) is the inspector's, in a build without .inspection")
            }
            for href in inspectorPages {
                report(.buildLeak, href, "the page carries the inspector's panel in a build without .inspection")
            }
        }

        // assets only scripts name: served at their plain path, not content-addressed
        applySite(.scriptOnlyAsset)
        for path in tree.contentAddressing?.scriptOnly ?? [] {
            report(.scriptOnlyAsset, nil, "\(path) is named only in scripts, so it loads at its plain path")
        }

        // Markdown alternates with nothing but headings
        for page in visible {
            let key = ArtifactKey.text(StandardPath(rawPath: String(page.markdownHref.dropFirst())))
            guard case .text(let markdown)? = tree.entry(key)?.artifact else { continue }
            apply(.emptyMarkdown, page.href)
            let body = markdown.split(separator: "\n").contains { line in
                !line.trimmingCharacters(in: .whitespaces).isEmpty && !line.hasPrefix("#")
            }
            if !body {
                report(.emptyMarkdown, page.href, "its Markdown has nothing but headings")
            }
        }

        // the standards (site-standards.swift)
        let metrics = !runStandards ? [:] : standards(
            documents: documents,
            declared: declared,
            visible: visible,
            indexableHrefs: indexableHrefs,
            served: served,
            inbound: inbound,
            tree: tree,
            environment: environment,
            thresholds: settings.thresholds,
            report: report,
            apply: apply,
            applySite: applySite
        )
        // the conversion checks (site-conversion.swift)
        if runStandards {
            conversion(
                documents: documents,
                declared: declared,
                tree: tree,
                thresholds: settings.thresholds.conversion,
                report: report,
                apply: apply,
                applySite: applySite
            )
        }

        // exceptions
        applySite(.staleException)
        var excepted: Set<Site.Diagnostics.Exception> = []
        findings = findings.filter { finding in
            guard let exception = settings.exceptions.first(where: {
                $0.rule == finding.rule && finding.page.map($0.pages.contains) == true
            }) else {
                return true
            }
            excepted.insert(exception)
            return false
        }
        for exception in settings.exceptions where !excepted.contains(exception) {
            findings.append(
                .init(
                    rule: .staleException,
                    severity: .notice,
                    page: nil,
                    message: "\(exception.rule.rawValue) no longer fires on \(exception.pages.sorted().joined(separator: ", ")) (\(exception.reason))"
                )
            )
        }

        // most severe first, then by rule, page and message
        let sorted = findings.sorted { a, b in
            if a.severity != b.severity {
                return a.severity > b.severity
            }
            return (a.rule.rawValue, a.page ?? "", a.message) < (b.rule.rawValue, b.page ?? "", b.message)
        }

        let checks = (Set(applied.keys).union(siteChecks)).sorted { $0.rawValue < $1.rawValue }.map { rule in
            Site.CheckRun(
                rule: rule,
                scope: siteChecks.contains(rule) ? .site : .page,
                pages: (applied[rule] ?? []).sorted()
            )
        }

        return Site.Evaluation(findings: sorted, checks: checks, metrics: metrics)
    }
}

/// The rendered `<title>` and meta description of a document.
struct HeadReading {
    let title: String?
    let description: String?

    init(_ document: HTMLDocument) {
        let elements = HTMLWalk.elements(document.head)
        title = elements.first { $0.tag == .title }.map { HTMLWalk.text($0.children) }
        description = elements.first {
            $0.tag == .meta && $0.attrs.value(for: "name") == "description"
        }?.attrs.value(for: "content")
    }
}

/// Element and text traversal over HTML nodes, including nodes that wrap
/// children (groups, regions).
enum HTMLWalk {
    static func elements(
        _ nodes: [any HTMLNode],
        skipping attribute: String? = nil
    ) -> [HTMLElement] {
        var out: [HTMLElement] = []
        func visit(_ nodes: [any HTMLNode]) {
            for node in nodes {
                if let element = node as? HTMLElement {
                    if let attribute, element.attrs.value(for: attribute) != nil {
                        continue
                    }
                    out.append(element)
                    visit(element.children)
                } else {
                    visit(wrapped(node))
                }
            }
        }
        visit(nodes)
        return out
    }

    static func text(
        _ nodes: [any HTMLNode]
    ) -> String {
        var out = ""
        func visit(_ nodes: [any HTMLNode]) {
            for node in nodes {
                if let text = node as? HTMLText {
                    out += text.text
                } else if let element = node as? HTMLElement {
                    visit(element.children)
                } else {
                    visit(wrapped(node))
                }
            }
        }
        visit(nodes)
        return out.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func wrapped(
        _ node: any HTMLNode
    ) -> [any HTMLNode] {
        // a body kept as text: its nodes, made again
        if let sealed = node as? SealedBody {
            return (try? sealed.nodes()) ?? []
        }
        return Mirror(reflecting: node).children.flatMap { child -> [any HTMLNode] in
            if let nodes = child.value as? [any HTMLNode] { return nodes }
            if let one = child.value as? any HTMLNode { return [one] }
            return []
        }
    }
}
