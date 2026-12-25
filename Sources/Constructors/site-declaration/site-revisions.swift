import Foundation

// A site's revisions: what changed on which pages, when work on it started
// and when it went live. The pages' dates (`lastmod`, article markup), their
// histories, release notes and news all read these. Data in the repo, never
// written by a build or a deploy.

public extension Site {
    /// One change to a page, some pages or the site.
    struct Revision:
        Sendable,
        Hashable
    {
        /// What it touched. Typed by the declaration, so a renamed page
        /// can't leave a dangling reference.
        public enum Target:
            Sendable,
            Hashable
        {
            case page(Site.Page)
            /// One topic of a page: its item id (`restrictie`).
            case topic(Site.Page, String)
            /// The site as a whole (header, search, navigation): on no page.
            case site

            public var page: Site.Page? {
                switch self {
                case .page(let page), .topic(let page, _): return page
                case .site: return nil
                }
            }

            public var topic: String? {
                if case .topic(_, let id) = self { return id }
                return nil
            }
        }

        public enum Kind:
            String,
            Sendable,
            Hashable,
            CaseIterable
        {
            case published
            case revised
            case updated
            case corrected
            case expanded
            case commentary
        }

        /// Whether the text may appear on a public page. Whether a page
        /// shows it is the page's own choice.
        public enum Notice:
            String,
            Sendable,
            Hashable,
            CaseIterable
        {
            case `internal`
            case `public`
        }

        public let targets: [Target]
        public let kind: Kind
        public let text: String
        /// Why it changed, in its author's words: what prompted it. Leads
        /// the change where it is shown as a post.
        public let why: String?
        /// When work on it began: for our own changelog only.
        public let started: Site.Profile.Day?
        /// When it went live; nil is pending, unless its release is dated.
        public let published: Site.Profile.Day?
        public let notice: Notice
        /// Author ids (the site's registry).
        public let by: [String]

        public init(
            _ targets: [Target],
            _ kind: Kind,
            _ text: String,
            why: String? = nil,
            started: Site.Profile.Day? = nil,
            published: Site.Profile.Day? = nil,
            notice: Notice = .internal,
            by: [String] = []
        ) {
            self.targets = targets
            self.kind = kind
            self.text = text
            self.why = why
            self.started = started
            self.published = published
            self.notice = notice
            self.by = by
        }

        public init(
            _ page: Site.Page,
            _ kind: Kind,
            _ text: String,
            why: String? = nil,
            started: Site.Profile.Day? = nil,
            published: Site.Profile.Day? = nil,
            notice: Notice = .internal,
            by: [String] = []
        ) {
            self.init(
                [.page(page)],
                kind,
                text,
                why: why,
                started: started,
                published: published,
                notice: notice,
                by: by
            )
        }
    }

    /// A site's revisions, on their own or by release.
    struct Revisions:
        Sendable,
        Hashable
    {
        /// Revisions that go live together: its date is theirs, unless one
        /// has its own.
        public struct Release:
            Sendable,
            Hashable
        {
            /// Unique among the site's releases (`release-0-1-10`).
            public let id: String
            public let title: String
            /// nil until it is live.
            public let published: Site.Profile.Day?
            public let revisions: [Revision]

            public init(
                _ id: String,
                title: String,
                published: Site.Profile.Day?,
                _ revisions: [Revision]
            ) {
                self.id = id
                self.title = title
                self.published = published
                self.revisions = revisions
            }
        }

        /// A revision with what its release gives it.
        public struct Entry:
            Sendable,
            Hashable
        {
            public let revision: Revision
            /// The revision's kind; in a page's history, its first addition
            /// is the page's publication.
            public let kind: Revision.Kind
            /// The release's id.
            public let release: String?
            /// The revision's own date, or its release's; nil is pending.
            public let published: Site.Profile.Day?

            /// The topics it touched on `page`.
            public func topics(
                on page: Site.Page
            ) -> [String] {
                revision.targets.filter { $0.page?.pageKey == page.pageKey }.compactMap(\.topic)
            }
        }

        public let releases: [Release]
        /// Revisions outside a release.
        public let single: [Revision]

        public init(
            _ single: [Revision] = [],
            releases: [Release] = []
        ) {
            self.single = single
            self.releases = releases
        }

        public static let none = Revisions()

        public var isEmpty: Bool {
            entries.isEmpty
        }

        /// Every revision, oldest first and pending ones last; those of one
        /// day in the order they are declared.
        public var entries: [Entry] {
            let all = releases.flatMap { release in
                release.revisions.map {
                    Entry(revision: $0, kind: $0.kind, release: release.id, published: $0.published ?? release.published)
                }
            } + single.map {
                Entry(revision: $0, kind: $0.kind, release: nil, published: $0.published)
            }
            return all.enumerated().sorted { a, b in
                switch (a.element.published, b.element.published) {
                case (let x?, let y?) where x != y: return x < y
                case (.some, nil): return true
                case (nil, .some): return false
                default: return a.offset < b.offset
                }
            }.map(\.element)
        }

        /// Everything that names `page` or a topic on it, oldest first,
        /// internal and pending revisions included: for our own eyes. Its
        /// first addition is its publication.
        public func history(
            of page: Site.Page
        ) -> [Entry] {
            var isPublished = false
            return entries
                .filter { entry in entry.revision.targets.contains { $0.page?.pageKey == page.pageKey } }
                .map { entry in
                    guard [.published, .expanded].contains(entry.kind) else { return entry }
                    defer { isPublished = true }
                    return Entry(
                        revision: entry.revision,
                        kind: isPublished ? .expanded : .published,
                        release: entry.release,
                        published: entry.published
                    )
                }
        }

        /// The part of `page`'s history a public page may show: live, and
        /// with a public notice.
        public func notices(
            of page: Site.Page
        ) -> [Entry] {
            history(of: page).filter { $0.published != nil && $0.revision.notice == .public }
        }

        /// What a public page may say about the site as a whole (a launch, a
        /// new header), oldest first: live, and with a public notice.
        public var siteNotices: [Entry] {
            entries.filter {
                $0.published != nil && $0.revision.notice == .public && $0.revision.targets.contains(.site)
            }
        }

        /// When `page` went live and last changed, from its live revisions,
        /// internal ones included: a date says nothing about the change.
        public func dates(
            of page: Site.Page
        ) -> Site.Page.Dates {
            let days = history(of: page).compactMap(\.published)
            return .init(published: days.first, modified: days.last)
        }

        /// What isn't live yet.
        public var pending: [Entry] {
            entries.filter { $0.published == nil }
        }

        /// What is wrong with the revisions of a site with these `pages`.
        public func problems(
            pages: [Site.Page]
        ) -> [String] {
            let known = Set(pages.map(\.pageKey))
            var out: [String] = []
            for entry in entries {
                if let started = entry.revision.started, let published = entry.published, published < started {
                    out.append("\"\(entry.revision.text)\" is published \(published), before it started (\(started))")
                }
                for page in entry.revision.targets.compactMap(\.page) where !known.contains(page.pageKey) {
                    out.append("\"\(entry.revision.text)\" is about \(page.href), which isn't a page of this site")
                }
            }
            let ids = Dictionary(grouping: releases, by: \.id).filter { $0.value.count > 1 }.keys.sorted()
            return out + ids.map { "two releases are called \($0)" }
        }
    }
}

public extension Site.Declaring {
    static var revisions: Site.Revisions {
        .none
    }

    /// A page's dates: what it declares, moved on by its live revisions.
    static func dates(
        of page: Site.Page
    ) -> Site.Page.Dates {
        let revised = revisions.dates(of: page)
        return .init(
            published: page.dates.published ?? revised.published,
            modified: [page.dates.modified, revised.modified].compactMap { $0 }.max()
        )
    }
}
