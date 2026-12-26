import CSS
import Foundation
import HTML
import Path
import Primitives

public extension Site {
    /// What a build looks like from the inside, for the build inspector: every
    /// declared page with its audience, listing and place in the menu, and the
    /// diagnostics findings of this build and of the public build of the same
    /// code. Deterministic: no clock, no network.
    struct BuildReport:
        Sendable,
        Hashable,
        Codable
    {
        public struct Page:
            Sendable,
            Hashable,
            Codable
        {
            /// Where the page sits in the menu (`Site.NavigationTree`).
            public enum Navigation:
                Sendable,
                Hashable,
                Codable
            {
                case home
                /// The labels from the top level to the page.
                case menu(trail: [String])
                /// Left out on purpose (`Site.Navigation.exclude`).
                case excluded(reason: String)
                case unlisted
                case `internal`
            }

            public let href: String
            public let title: String
            public let summary: String?
            /// Route segments; the tree's nesting.
            public let path: [String]
            public let audience: Audience
            public let listing: Site.Listing
            /// Served by this build.
            public let inBuild: Bool
            public let noindex: Bool
            public let markdown: Bool
            public let navigation: Navigation
            /// Measurements in this build (words, sizes, schema types).
            public let metrics: Site.PageMetrics?
            public let kind: Site.Page.Kind?
            public let terms: [String]
        }

        public let host: String
        public let environment: String
        public let pages: [Page]
        public let findings: [Site.Diagnostic]
        /// The public build's findings, when the report was made in another
        /// build (what would block going live).
        public let publicFindings: [Site.Diagnostic]?
        /// What each check ran on in this build, and in the public build.
        public let checks: [Site.CheckRun]
        public let publicChecks: [Site.CheckRun]?
        /// Against the previous build and live, when a history is kept
        /// (`Site.ReportHistory`).
        public var comparisons: [Site.ReportComparison] = []

        public func page(
            _ href: String
        ) -> Page? {
            pages.first { $0.href == href }
        }

        public func findings(
            for href: String
        ) -> [Site.Diagnostic] {
            findings.filter { $0.page == href }
        }

        public func publicFindings(
            for href: String
        ) -> [Site.Diagnostic] {
            (publicFindings ?? []).filter { $0.page == href }
        }

        /// Pretty-printed, keys sorted: `report.json`.
        public func json() throws -> String {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            return String(decoding: try encoder.encode(self), as: UTF8.self) + "\n"
        }
    }

    /// How a build shows its inspector: a panel added to every page, the
    /// `/_build/` page and the inspector's stylesheet. Constructors builds the
    /// report and places the files; the look comes from the caller
    /// (Components: `Site.Inspection.standard`). A site applies it to its
    /// finished tree with `inspected(_:in:inspection:publicBuild:)`, which
    /// does nothing in a build without `.inspection`; `build.leak` fails such
    /// a build if any of it is there anyway.
    struct Inspection:
        Sendable
    {
        public var panel: @Sendable (Site.BuildReport, Site.Page) -> [any HTMLNode]
        public var page: @Sendable (Site.BuildReport) -> HTMLDocument
        public var stylesheet: CSSStyleSheet
        /// Served as `/_build/inspector.js` and loaded deferred, when set
        /// (copy buttons and the like).
        public var script: String?
        /// Inline at the end of every inspected page's head, before the
        /// page's own scripts run, when set: what has to be in place early
        /// (catching runtime errors, watching events).
        public var earlyScript: String?

        public init(
            panel: @escaping @Sendable (Site.BuildReport, Site.Page) -> [any HTMLNode],
            page: @escaping @Sendable (Site.BuildReport) -> HTMLDocument,
            stylesheet: CSSStyleSheet,
            script: String? = nil,
            earlyScript: String? = nil
        ) {
            self.panel = panel
            self.page = page
            self.stylesheet = stylesheet
            self.script = script
            self.earlyScript = earlyScript
        }

        /// Where the inspector's files live.
        public static let root = "_build"
        public static let pageHref = "/_build/"
        public static let reportHref = "/_build/report.json"
        public static let stylesheetHref = "/_build/inspector.css"
        public static let scriptHref = "/_build/inspector.js"
        /// The attribute on the panel's root: diagnostics skip what is
        /// inside it, and `build.leak` looks for it.
        public static let marker = "data-build-inspector"
    }
}

public extension Site.Declaring {
    /// The last step of a site's build, on the finished tree (sources
    /// added). In builds with `.inspection`: `tree` with the inspector,
    /// `publicBuild` (the site's own `tree(in: .public)`) giving the public
    /// findings, what would block going live. In other builds: the gate for
    /// the standards the site made errors (`promotesStandards`), which
    /// throws `DiagnosticsFailure` like the build rules do; otherwise `tree`
    /// as it is.
    static func inspected(
        _ tree: ArtifactTree,
        in environment: BuildEnvironment,
        inspection: Site.Inspection,
        settings: Site.Diagnostics? = nil,
        publicBuild: () throws -> ArtifactTree
    ) throws -> ArtifactTree {
        let settings = settings ?? diagnostics

        guard environment.has(.inspection) else {
            if settings.promotesStandards(in: environment) {
                let findings = evaluate(tree, in: environment, settings: settings).findings
                if findings.contains(where: { $0.severity == .error }) {
                    throw Site.DiagnosticsFailure(host: host, findings: findings)
                }
            }
            return tree
        }

        let evaluation = evaluate(tree, in: environment, settings: settings)
        let publicEvaluation: Site.Evaluation
        do {
            publicEvaluation = evaluate(try publicBuild(), in: .public, settings: settings)
        } catch let failure as Site.DiagnosticsFailure {
            // a public build that fails still reports its findings
            publicEvaluation = Site.Evaluation(findings: failure.findings, checks: [], metrics: [:])
        }

        var report = buildReport(in: environment, evaluation: evaluation, publicEvaluation: publicEvaluation, tree: tree)
        // what changed since the previous build and live, where a history
        // is kept; a history that can't be read or written doesn't stop the
        // build
        // build; the log says which history it used, or why there is none
        if let history = Site.ReportHistory.environment {
            do {
                report = try history.record(report)
                fputs("[inspection] \(host): report history \(history.directory.path) (\(report.comparisons.map(\.against).joined(separator: ", ")))\n", stderr)
            } catch {
                fputs("[inspection] \(host): report history \(history.directory.path) failed: \(error)\n", stderr)
            }
        } else {
            fputs("[inspection] \(host): no report history (SITE_REPORTS unset, or relative without RUNTIME_DIRECTORY)\n", stderr)
        }

        var tree = tree
        try addInspection(
            inspection,
            report: report,
            to: &tree
        )
        return tree
    }

    /// The report for `environment`'s build in `tree`.
    static func buildReport(
        in environment: BuildEnvironment,
        evaluation: Site.Evaluation,
        publicEvaluation: Site.Evaluation?,
        tree: ArtifactTree
    ) -> Site.BuildReport {
        let visible = Set(pages(in: environment).map(\.href))
        let navigation = navigationTree(in: environment)
        let markdown = Set(
            tree.entries.compactMap { entry -> String? in
                guard case .text = entry.key else { return nil }
                let path = entry.path.rendered(asRootPath: true)
                return path.hasSuffix(".md") ? path : nil
            }
        )
        let byPath = Dictionary(pages.map { ($0.path, $0) }, uniquingKeysWith: { first, _ in first })

        func status(_ page: Site.Page) -> Site.BuildReport.Page.Navigation {
            if page.path.isEmpty { return .home }
            let internalAncestor = (0...page.path.count).contains { length in
                byPath[Array(page.path.prefix(length))]?.audience == .internal
            }
            if internalAncestor { return .internal }
            if !isListed(page) { return .unlisted }
            if let reason = navigation.exclusions[page] { return .excluded(reason: reason) }
            let trail = navigation.trail(to: page)
            if !trail.isEmpty { return .menu(trail: trail.map(\.label)) }
            // under an excluded page
            return .excluded(reason: "under an excluded page")
        }

        return Site.BuildReport(
            host: host,
            environment: environment.identifier.rawValue,
            pages: pages.map { page in
                .init(
                    href: page.href,
                    title: page.title,
                    summary: page.summary,
                    path: page.path,
                    audience: page.audience,
                    listing: effectiveListing(of: page),
                    inBuild: visible.contains(page.href),
                    noindex: isNoindex(page, in: environment),
                    markdown: markdown.contains(page.markdownHref),
                    navigation: status(page),
                    metrics: evaluation.metrics[page.href],
                    kind: page.kind,
                    terms: page.terms
                )
            },
            findings: evaluation.findings,
            publicFindings: publicEvaluation?.findings,
            checks: evaluation.checks,
            publicChecks: publicEvaluation?.checks
        )
    }

    /// Adds the inspector to `tree`: the panel at the end of every declared
    /// page's body (and the inspector's stylesheet in its head), `/_build/`,
    /// `report.json` and `inspector.css`.
    static func addInspection(
        _ inspection: Site.Inspection,
        report: Site.BuildReport,
        to tree: inout ArtifactTree
    ) throws {
        let declared = Dictionary(pages.map { ($0.href, $0) }, uniquingKeysWith: { first, _ in first })

        for entry in tree.entries {
            guard case .document(let document) = entry.artifact else { continue }
            let path = entry.path.rendered(asRootPath: true)
            let href = path.hasSuffix("/index.html") ? String(path.dropLast("index.html".count)) : path
            guard let page = declared[href] else { continue }

            var inspected = document
            inspected.head.append(HTML.link(.stylesheet(href: Site.Inspection.stylesheetHref)))
            if let early = inspection.earlyScript {
                inspected.head.append(HTML.scriptInline(early))
            }
            if inspection.script != nil {
                inspected.head.append(HTML.script(src: Site.Inspection.scriptHref, .bool("defer", true)))
            }
            inspected.body.append(contentsOf: inspection.panel(report, page))
            tree.replace(entry.key, with: .document(inspected))
        }

        let root = Site.Inspection.root
        try tree.add(
            .text(inspection.page(report).render()),
            as: .text(StandardPath(rawPath: root + "/index.html"))
        )
        try tree.add(
            .text(try report.json()),
            as: .text(StandardPath(rawPath: root + "/report.json"))
        )
        try tree.add(
            .text(inspection.stylesheet.render()),
            as: .text(StandardPath(rawPath: root + "/inspector.css"))
        )
        if let script = inspection.script {
            try tree.add(
                .text(script),
                as: .text(StandardPath(rawPath: root + "/inspector.js"))
            )
        }
    }
}

extension ArtifactTree {
    /// Puts `artifact` in place of `key`'s (same path, same addressing).
    mutating func replace(
        _ key: ArtifactKey,
        with artifact: Artifact
    ) {
        guard let index = entries.firstIndex(where: { $0.key == key }) else { return }
        let entry = entries[index]
        entries[index] = Entry(
            key: entry.key,
            path: entry.path,
            artifact: artifact,
            addressing: entry.addressing,
            rewritten: nil
        )
        cache = ArtifactBytesCache()
    }
}
