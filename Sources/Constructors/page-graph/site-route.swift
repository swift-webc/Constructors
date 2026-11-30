import FileTypes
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

    /// The file type of a file route (`.text(.html)` for `contact.html`);
    /// nil for a directory route.
    public let filetype:
        AnyFileType?

    /// Direct construction from resolved segment arrays remains inside
    /// Constructors graph resolution. External transport adapters should enter
    /// through `SiteRoute(parsingPath:)` rather than manufacturing resolved
    /// segment-array state.
    init(
        resolvedSegments:
            [Segment],
        filetype:
            AnyFileType? = nil
    ) {
        self.segments =
            resolvedSegments
        self.filetype =
            filetype
    }

    func appending(
        _ segment:
            Segment,
        filetype:
            AnyFileType? = nil
    ) -> SiteRoute {
        SiteRoute(
            resolvedSegments:
                segments
                + [
                    segment,
                ],
            filetype:
                filetype
        )
    }

    /// URL serialization of this logical route. A file route
    /// (`contact` as `.html`) ends in its extension, a directory route in `/`.
    ///
    /// This is a derived representation, not the route's authoritative
    /// identity.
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

        return joined + (filetype?.component ?? "/")
    }

    /// Whether the route is a file (`/contact.html`) rather than a
    /// directory page (`/contact/`).
    public var isFile:
        Bool
    {
        filetype != nil
    }

    public var description:
        String
    {
        href
    }
}
