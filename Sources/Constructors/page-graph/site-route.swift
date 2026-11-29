public struct SiteRoute:
    Sendable,
    Hashable,
    CustomStringConvertible
{
    /// One logical URL-route segment.
    ///
    /// This deliberately carries no filesystem kind such as `.directory`
    /// or `.file`. Those concepts belong to later materialization.
    public struct Segment:
        Sendable,
        Hashable,
        CustomStringConvertible,
        ExpressibleByStringLiteral
    {
        public let rawValue:
            String

        public init(
            _ rawValue:
                String
        ) {
            self.rawValue =
                rawValue
        }

        public init(
            stringLiteral value:
                String
        ) {
            self.init(
                value
            )
        }

        public var description:
            String
        {
            rawValue
        }
    }

    public static let root =
        SiteRoute(
            resolvedSegments:
                []
        )

    public let segments:
        [Segment]

    /// Direct construction from resolved segment arrays remains inside
    /// Constructors graph resolution. External transport adapters should enter
    /// through `SiteRoute(parsingPath:)` rather than manufacturing resolved
    /// segment-array state.
    init(
        resolvedSegments:
            [Segment]
    ) {
        self.segments =
            resolvedSegments
    }

    func appending(
        _ segment:
            Segment
    ) -> SiteRoute {
        SiteRoute(
            resolvedSegments:
                segments
                + [
                    segment,
                ]
        )
    }

    /// URL serialization of this logical route.
    ///
    /// This is a derived representation, not the route's authoritative
    /// identity. A route ending in a file (`contact.html`) has no trailing
    /// slash.
    public var href:
        String
    {
        guard
            !segments.isEmpty
        else {
            return "/"
        }

        let joined =
            "/"
            + segments
                .map(
                    \.rawValue
                )
                .joined(
                    separator:
                        "/"
                )

        return isFile ? joined : joined + "/"
    }

    /// Whether the route names a file (`…/contact.html`) rather than a
    /// directory page (`…/contact/`): its last segment is an HTML file name.
    public var isFile:
        Bool
    {
        segments.last.map { Self.isFileName($0.rawValue) } ?? false
    }

    /// `contact.html`, `reactiviteit.htm`.
    public static func isFileName(
        _ segment: String
    ) -> Bool {
        let lowered = segment.lowercased()
        return lowered.hasSuffix(".html") || lowered.hasSuffix(".htm")
    }

    public var description:
        String
    {
        href
    }
}
