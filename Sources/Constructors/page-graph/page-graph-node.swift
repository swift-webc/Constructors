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
    var children: [Self] { get }
}

public extension PageGraphNode {
    var filetype: AnyFileType? { nil }
}
