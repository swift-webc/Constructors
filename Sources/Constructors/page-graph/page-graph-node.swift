import FileTypes
import Path
import Primitives

public protocol PageGraphNode: Sendable {
    associatedtype PageIdentifier: StringIdentifier

    var identifier: PageIdentifier { get }
    var slug: PathSegment? { get }
    /// The file type of a file page (`contact.html`); nil for a directory
    /// page (the default).
    var filetype: AnyFileType? { get }
    var title: String { get }
    var visibility: Set<BuildEnvironment> { get }
    /// Whether the page exists in a build; the default checks `visibility`,
    /// pages with an audience answer by the build's traits.
    func isVisible(in environment: BuildEnvironment) -> Bool
    var children: [Self] { get }
}

public extension PageGraphNode {
    var filetype: AnyFileType? { nil }

    /// Whether the page exists in `environment`'s build; by default, when
    /// `visibility` lists it.
    func isVisible(
        in environment: BuildEnvironment
    ) -> Bool {
        visibility.contains(environment)
    }
}
