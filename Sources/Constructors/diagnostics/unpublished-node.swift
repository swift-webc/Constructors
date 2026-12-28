import HTML

/// A node that may stand on a page we read ourselves and never on one the
/// public gets: an editor's note, an open question. The build rule
/// `build.unpublished_node` finds it by this type, in the page's nodes and
/// before they are text, and fails an indexed build that has one.
public protocol UnpublishedNode: HTMLNode {
    /// What is still open, for the build's message.
    var pending: String { get }
}

public enum UnpublishedMark {
    /// On the rendered element. Only for a node someone turned into text
    /// before the page was built (`snippet()` in a table cell), where the
    /// type is gone.
    public static let attribute = "data-unpublished"
}
