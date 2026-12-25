import Foundation
import Primitives
import Readers
import Writers

public extension Site {
    /// What changed between two reports of a site, on the public side (what
    /// goes live): findings added and fixed, pages added and removed, and
    /// per page its title, description, words, weight and schema types.
    struct ReportComparison:
        Sendable,
        Hashable,
        Codable
    {
        public struct PageChange:
            Sendable,
            Hashable,
            Codable
        {
            public let href: String
            public let title: String
            public let changes: [String]
        }

        /// "previous build" or "live".
        public let against: String
        /// What this build lost that the other had: a listed page gone or
        /// noindexed (errors), much less text or structured data dropped
        /// (warnings). Rules `regress.*`.
        public let regressions: [Site.Diagnostic]
        public let added: [Site.Diagnostic]
        public let fixed: [Site.Diagnostic]
        public let pages: [PageChange]

        public var isEmpty: Bool {
            regressions.isEmpty && added.isEmpty && fixed.isEmpty && pages.isEmpty
        }

        /// `current` against `baseline`. A finding is the same finding when
        /// its rule and page are (a site finding also its message), so a
        /// changed count in a message isn't "fixed and added".
        public init(
            _ current: Site.BuildReport,
            against baseline: Site.BuildReport,
            label: String
        ) {
            func key(_ finding: Site.Diagnostic) -> String {
                finding.rule.rawValue + "|" + (finding.page ?? "site:" + finding.message)
            }
            let now = current.publicFindings ?? current.findings
            let before = baseline.publicFindings ?? baseline.findings
            let nowKeys = Set(now.map(key))
            let beforeKeys = Set(before.map(key))

            self.against = label
            self.added = now.filter { !beforeKeys.contains(key($0)) && $0.severity != .notice }
            self.fixed = before.filter { !nowKeys.contains(key($0)) && $0.severity != .notice }

            var regressions: [Site.Diagnostic] = []
            func regress(_ rule: Site.DiagnosticRule, _ severity: Site.DiagnosticSeverity, _ href: String, _ message: String) {
                regressions.append(.init(rule: rule, severity: severity, page: href, message: message + " (since the \(label))"))
            }

            var changes: [PageChange] = []
            let old = Dictionary(baseline.pages.map { ($0.href, $0) }, uniquingKeysWith: { first, _ in first })
            let new = Dictionary(current.pages.map { ($0.href, $0) }, uniquingKeysWith: { first, _ in first })
            for page in current.pages where page.inBuild {
                guard let was = old[page.href], was.inBuild else {
                    changes.append(.init(href: page.href, title: page.title, changes: ["new page"]))
                    continue
                }
                var lines: [String] = []
                if let a = was.metrics, let b = page.metrics {
                    if a.title != b.title { lines.append("title: \"\(a.title)\" → \"\(b.title)\"") }
                    if a.description != b.description { lines.append("description: \(a.descriptionLength) → \(b.descriptionLength) characters") }
                    if let before = a.h1, before != b.h1 { lines.append("h1: \"\(before)\" → \"\(b.h1 ?? "")\"") }
                    if a.words != b.words { lines.append("words: \(a.words) → \(b.words) (\(b.words > a.words ? "+" : "")\(b.words - a.words))") }
                    let delta = b.pageBytes - a.pageBytes
                    if abs(delta) >= 20_000 { lines.append("loads: \(a.pageBytes / 1000) → \(b.pageBytes / 1000) KB") }
                    let addedTypes = Set(b.schemaTypes).subtracting(a.schemaTypes).sorted()
                    let removedTypes = Set(a.schemaTypes).subtracting(b.schemaTypes).sorted()
                    if !addedTypes.isEmpty || !removedTypes.isEmpty {
                        lines.append("schema: " + (addedTypes.map { "+" + $0 } + removedTypes.map { "−" + $0 }).joined(separator: " "))
                    }
                }
                if was.listing == .listed {
                    if page.noindex, !was.noindex {
                        regress(.regressNoindex, .error, page.href, "a listed page became noindex")
                    }
                    if let a = was.metrics, let b = page.metrics {
                        // a third of the text and at least 100 words gone
                        if a.words - b.words >= 100, Double(b.words) <= Double(a.words) * 0.7 {
                            regress(.regressWords, .warning, page.href, "words: \(a.words) → \(b.words)")
                        }
                        let lost = Set(a.schemaTypes).subtracting(b.schemaTypes).sorted()
                        if !lost.isEmpty {
                            regress(.regressSchema, .warning, page.href, "structured data dropped: \(lost.joined(separator: ", "))")
                        }
                        // rewording is a change; losing the term it is
                        // meant to be found by is a loss
                        func lostTerm(_ before: String, _ after: String) -> String? {
                            page.terms.first.flatMap { term in
                                before.lowercased().contains(term.lowercased()) && !after.lowercased().contains(term.lowercased()) ? term : nil
                            }
                        }
                        if let term = lostTerm(a.title, b.title) {
                            regress(.regressTitle, .warning, page.href, "the title lost \"\(term)\": \"\(a.title)\" → \"\(b.title)\"")
                        }
                        if let before = a.h1, !before.isEmpty {
                            let after = b.h1 ?? ""
                            if after.isEmpty {
                                regress(.regressHeading, .warning, page.href, "the h1 is gone: \"\(before)\"")
                            } else if let term = lostTerm(before, after) {
                                regress(.regressHeading, .warning, page.href, "the h1 lost \"\(term)\": \"\(before)\" → \"\(after)\"")
                            }
                        }
                        if !a.description.isEmpty, b.description.isEmpty {
                            regress(.regressDescription, .warning, page.href, "the meta description is gone")
                        }
                        if let before = a.canonical, before != b.canonical {
                            regress(.regressCanonical, .warning, page.href, "canonical: \(before) → \(b.canonical ?? "none")")
                        }
                        if b.pageBytes - a.pageBytes >= 100_000, Double(b.pageBytes) >= Double(a.pageBytes) * 1.25 {
                            regress(.regressWeight, .notice, page.href, "loads: \(a.pageBytes / 1000) → \(b.pageBytes / 1000) KB")
                        }
                    }
                }
                if was.navigation != page.navigation { lines.append("menu: changed") }
                if was.listing != page.listing { lines.append("listing: \(was.listing.rawValue) → \(page.listing.rawValue)") }
                if !lines.isEmpty {
                    changes.append(.init(href: page.href, title: page.title, changes: lines))
                }
            }
            for page in baseline.pages where page.inBuild && new[page.href]?.inBuild != true {
                changes.append(.init(href: page.href, title: page.title, changes: ["page removed"]))
                if page.listing == .listed, !page.noindex {
                    regress(.regressRemoved, .error, page.href, "a listed page is gone: redirect it or restore it")
                }
            }
            self.pages = changes
            self.regressions = regressions
        }
    }

    /// Reports kept per host, so a build can say what changed: `latest.json`
    /// (this build), `previous.json` (the build before that differed) and
    /// `live.json` (the build that went live, copied there by the live
    /// deploy). The directory is `SITE_REPORTS`; without it nothing is read
    /// or written (local builds, the CLI, live itself).
    struct ReportHistory:
        Sendable
    {
        public let directory: URL

        public init(
            directory: URL
        ) {
            self.directory = directory
        }

        /// The history `SITE_REPORTS` names, if any. A relative path is under
        /// the service's data root (`RUNTIME_DIRECTORY`, set per tier by the
        /// runtime), so one setting serves every tier.
        public static var environment: ReportHistory? {
            let variables = ProcessInfo.processInfo.environment
            guard let path = variables["SITE_REPORTS"], !path.isEmpty else { return nil }
            let expanded = (path as NSString).expandingTildeInPath
            if expanded.hasPrefix("/") {
                return ReportHistory(directory: URL(fileURLWithPath: expanded))
            }
            guard let root = variables["RUNTIME_DIRECTORY"], !root.isEmpty else { return nil }
            return ReportHistory(directory: URL(fileURLWithPath: root).appendingPathComponent(expanded))
        }

        func url(
            _ host: String,
            _ name: String
        ) -> URL {
            directory.appendingPathComponent(host).appendingPathComponent(name + ".json")
        }

        public func load(
            _ host: String,
            _ name: String
        ) -> Site.BuildReport? {
            guard let text = try? TextFileReader(url(host, name)).read(options: .init(missingFilePolicy: .returnEmpty)).text,
                  !text.isEmpty
            else {
                return nil
            }
            return try? JSONDecoder().decode(Site.BuildReport.self, from: Data(text.utf8))
        }

        func save(
            _ report: Site.BuildReport,
            _ host: String,
            _ name: String
        ) throws {
            _ = try FileWriter(url(host, name)).write(try report.json(), options: .overwriteWithoutBackup)
        }

        /// `report` with its comparisons against the previous build and live,
        /// kept as the latest. The latest so far becomes the previous only
        /// when this build differs from it (a restart keeps the history).
        public func record(
            _ report: Site.BuildReport
        ) throws -> Site.BuildReport {
            let host = report.host
            var previous = load(host, "previous")
            if let latest = load(host, "latest"), latest.withoutComparisons != report.withoutComparisons {
                try save(latest.withoutComparisons, host, "previous")
                previous = latest
            }

            var recorded = report.withoutComparisons
            recorded.comparisons = [
                previous.map { Site.ReportComparison(report, against: $0, label: "previous build") },
                load(host, "live").map { Site.ReportComparison(report, against: $0, label: "live") },
            ].compactMap { $0 }
            try save(recorded.withoutComparisons, host, "latest")
            return recorded
        }
    }
}

public extension Site.DiagnosticRule {
    static let regressRemoved: Self = "regress.removed"
    static let regressNoindex: Self = "regress.noindex"
    static let regressWords: Self = "regress.words"
    static let regressSchema: Self = "regress.schema"
    static let regressTitle: Self = "regress.title"
    static let regressHeading: Self = "regress.h1"
    static let regressDescription: Self = "regress.description"
    static let regressCanonical: Self = "regress.canonical"
    static let regressWeight: Self = "regress.weight"
}

public extension Site.BuildReport {
    /// The report without its comparisons (what a build is, not how it
    /// relates to others).
    var withoutComparisons: Site.BuildReport {
        var copy = self
        copy.comparisons = []
        return copy
    }
}
