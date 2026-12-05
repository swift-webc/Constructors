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
        /// Severity overrides per rule; `.indexed` builds raise
        /// `escalatedWhenIndexed` to errors.
        public var severities: [DiagnosticRule: DiagnosticSeverity]
        public var escalatedWhenIndexed: Set<DiagnosticRule>

        public init(
            exceptions: [Exception] = [],
            severities: [DiagnosticRule: DiagnosticSeverity] = [:],
            escalatedWhenIndexed: Set<DiagnosticRule> = [.duplicateTitle, .unreachableInBuild]
        ) {
            self.exceptions = exceptions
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
        ]

        func severity(
            of rule: DiagnosticRule,
            in environment: BuildEnvironment
        ) -> DiagnosticSeverity {
            if environment.has(.indexed), escalatedWhenIndexed.contains(rule) {
                return .error
            }
            return severities[rule] ?? Self.defaults[rule] ?? .warning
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
    ]

    /// What the rule checks, in one line.
    var explanation: String {
        switch self {
        case .buildLeak: return "The inspector stays out of builds without .inspection"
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
        default: return rawValue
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
        settings: Site.Diagnostics? = nil
    ) -> [Site.Diagnostic] {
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

        let indexable = documents.filter { entry in
            guard let page = declared[entry.href] else { return false }
            return environment.has(.indexed) && page.listing == .listed
        }

        // titles and descriptions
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
        for page in visible where page.listing == .listed && (page.summary ?? "").isEmpty {
            report(.missingSummary, page.href, "listed page without a summary")
        }

        // content and links
        var inbound: [String: Int] = [:]
        for (href, document) in documents {
            // the inspector's panel is not the page's content or its links
            let elements = HTMLWalk.elements(document.body, skipping: Site.Inspection.marker)

            let headings = elements.filter { $0.tag == .h1 }.count
            if declared[href] != nil, headings != 1 {
                report(.headingOne, href, "\(headings) <h1> elements")
            }

            var seenTargets: Set<String> = []
            for element in elements where element.tag == .a {
                guard let raw = element.attrs.value(for: "href"),
                      raw.hasPrefix("/"), !raw.hasPrefix("//")
                else {
                    continue
                }
                let target = String(raw.prefix { $0 != "#" && $0 != "?" })
                guard !target.isEmpty else { continue }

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

        for page in visible where page.listing == .listed && !page.path.isEmpty && inbound[page.href, default: 0] == 0 {
            report(.orphan, page.href, "no other page in this build links here")
        }

        // navigation deltas
        for issue in navigationTree(in: environment).issues {
            switch issue.kind {
            case .invalid: report(.navigationInvalid, issue.page, issue.message)
            case .stale: report(.navigationStale, issue.page, issue.message)
            }
        }

        // the inspector only where the build has it
        if !environment.has(.inspection) {
            let root = Site.Inspection.root + "/"
            for entry in tree.entries where entry.path.rendered(asRootPath: false).hasPrefix(root) {
                report(.buildLeak, nil, "\(entry.path.rendered(asRootPath: true)) is the inspector's, in a build without .inspection")
            }
            for (href, document) in documents
            where HTMLWalk.elements(document.body).contains(where: { $0.attrs.value(for: Site.Inspection.marker) != nil }) {
                report(.buildLeak, href, "the page carries the inspector's panel in a build without .inspection")
            }
        }

        // assets only scripts name: served at their plain path, not content-addressed
        for path in tree.contentAddressing?.scriptOnly ?? [] {
            report(.scriptOnlyAsset, nil, "\(path) is named only in scripts, so it loads at its plain path")
        }

        // Markdown alternates with nothing but headings
        for page in visible {
            let key = ArtifactKey.text(StandardPath(rawPath: String(page.markdownHref.dropFirst())))
            guard case .text(let markdown)? = tree.entry(key)?.artifact else { continue }
            let body = markdown.split(separator: "\n").contains { line in
                !line.trimmingCharacters(in: .whitespaces).isEmpty && !line.hasPrefix("#")
            }
            if !body {
                report(.emptyMarkdown, page.href, "its Markdown has nothing but headings")
            }
        }

        // exceptions
        var applied: Set<Site.Diagnostics.Exception> = []
        findings = findings.filter { finding in
            guard let exception = settings.exceptions.first(where: {
                $0.rule == finding.rule && finding.page.map($0.pages.contains) == true
            }) else {
                return true
            }
            applied.insert(exception)
            return false
        }
        for exception in settings.exceptions where !applied.contains(exception) {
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
        return findings.sorted { a, b in
            if a.severity != b.severity {
                return a.severity > b.severity
            }
            return (a.rule.rawValue, a.page ?? "", a.message) < (b.rule.rawValue, b.page ?? "", b.message)
        }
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

    private static func wrapped(
        _ node: any HTMLNode
    ) -> [any HTMLNode] {
        Mirror(reflecting: node).children.flatMap { child -> [any HTMLNode] in
            if let nodes = child.value as? [any HTMLNode] { return nodes }
            if let one = child.value as? any HTMLNode { return [one] }
            return []
        }
    }
}
