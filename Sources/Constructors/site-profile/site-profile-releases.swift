import Foundation

public extension Site.Profile {
    /// A versioned release of something the organization publishes (a
    /// knowledge base, an app), as plain values: what a product's own
    /// release notes declare, mapped into profile events by level.
    struct Release:
        Sendable,
        Equatable
    {
        public var major: Int
        public var minor: Int
        public var patch: Int
        public var date: Day
        public var title: String
        public var summary: String?
        public var link: URL?

        public init(
            major: Int,
            minor: Int,
            patch: Int,
            date: Day,
            title: String,
            summary: String? = nil,
            link: URL? = nil
        ) {
            self.major = major
            self.minor = minor
            self.patch = patch
            self.date = date
            self.title = title
            self.summary = summary
            self.link = link
        }

        public var version: String {
            "\(major).\(minor).\(patch)"
        }

        var ordered: (Int, Int, Int) {
            (major, minor, patch)
        }
    }

    /// How significant a release is. A release can have several levels
    /// (the first release, `0.1.0`, is both `.inception` and `.minor`).
    enum ReleaseLevel:
        String,
        Sendable,
        Hashable,
        CaseIterable
    {
        /// The first release of the product.
        case inception
        /// `x.0.0`.
        case major
        /// `x.y.0` with `y > 0`.
        case minor
        /// Everything else.
        case patch
    }

    /// The levels of `release` among `all` (inception is the lowest version).
    static func levels(
        of release: Release,
        among all: [Release]
    ) -> Set<ReleaseLevel> {
        var levels: Set<ReleaseLevel> = []
        if let first = all.min(by: { $0.ordered < $1.ordered }), first.ordered == release.ordered {
            levels.insert(.inception)
        }
        if release.patch == 0 && release.minor == 0 {
            levels.insert(.major)
        } else if release.patch == 0 {
            levels.insert(.minor)
        } else {
            levels.insert(.patch)
        }
        return levels
    }

    /// Events for the releases whose levels meet `levels`: one `.release`
    /// event each, id `<product>-<version>`, newest first. `title` words
    /// the event from the release and its levels; `visibility` says where
    /// the events go (news by default, not the history timeline).
    static func releaseEvents(
        _ releases: [Release],
        product: String,
        levels: Set<ReleaseLevel>,
        source: Source,
        verified: Day,
        visibility: Visibility = Visibility.everywhere.removing(.timeline).adding(.news),
        title: (Release, Set<ReleaseLevel>) -> String
    ) -> [Event] {
        releases
            .compactMap { release -> Event? in
                let own = Self.levels(of: release, among: releases)
                guard !own.isDisjoint(with: levels) else {
                    return nil
                }
                return Event(
                    id: "\(product)-\(release.version)",
                    date: release.date,
                    kind: .release,
                    title: title(release, own),
                    text: release.summary,
                    links: release.link.map { [$0] } ?? [],
                    Provenance(source, verified: verified, visibility: visibility)
                )
            }
            .sorted { $0.date > $1.date }
    }
}
