import Foundation
public enum StaticJavaScriptDocumentPlacement:
    Sendable,
    Equatable
{
    case headEnd
    case bodyEnd
}

/// Policy for connecting already-packaged static dependencies to documents.
///
/// The stylesheet `href` is derived from the stylesheet's planned path (W2),
/// so the two can't disagree. A different public base or origin belongs to
/// the path profile, not to a second string here.
///
/// Inline and external scripts may also choose different structural placement
/// without changing the script values or their attributes.
public struct StaticDocumentDependencyIntegrationPolicy:
    Sendable,
    Equatable
{

    /// The site's shared head; nil leaves each document's head as written.
    public let head:
        Site.Head?

    /// Absolute base for canonical and Open Graph URLs
    /// (`https://hondenmeesters.nl`). `Site.Declaring.artifactTree` sets it
    /// from the declaration, its one source; nil emits neither.
    public let canonicalBase:
        URL?

    public let inlineScriptPlacement:
        StaticJavaScriptDocumentPlacement

    public let externalScriptPlacement:
        StaticJavaScriptDocumentPlacement

    public init(
        head:
            Site.Head? = nil,
        canonicalBase:
            URL? = nil,
        inlineScriptPlacement:
            StaticJavaScriptDocumentPlacement =
                .bodyEnd,
        externalScriptPlacement:
            StaticJavaScriptDocumentPlacement =
                .bodyEnd
    ) {

        self.head =
            head

        self.canonicalBase =
            canonicalBase

        self.inlineScriptPlacement =
            inlineScriptPlacement

        self.externalScriptPlacement =
            externalScriptPlacement
    }
}

public extension StaticDocumentDependencyIntegrationPolicy {
    /// The same policy with the site's canonical base.
    func with(
        canonicalBase: URL
    ) -> Self {
        Self(
            head: head,
            canonicalBase: canonicalBase,
            inlineScriptPlacement: inlineScriptPlacement,
            externalScriptPlacement: externalScriptPlacement
        )
    }
}
