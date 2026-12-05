public struct NavigationNode: Sendable, Hashable {
    public var label: String
    public var path: String?
    public var children: [NavigationNode]
    /// Where a top-level item shows on wide screens (`.menu`: only in the
    /// menu).
    public var placement: NavigationPlacement

    public init(
        label: String,
        path: String? = nil,
        children: [NavigationNode] = [],
        placement: NavigationPlacement = .menu
    ) {
        self.label = label
        self.path = path
        self.children = children
        self.placement = placement
    }

    public var isLeaf: Bool {
        path != nil && children.isEmpty
    }

    public var hasChildren: Bool {
        !children.isEmpty
    }
}

/// Where a top-level navigation item shows. The bar shows `.primary` items
/// from tablet width and `.secondary` items on wide screens; everything
/// else, and whatever the bar has no room for at the current width, is in
/// the menu.
public enum NavigationPlacement:
    String,
    Sendable,
    Hashable,
    Codable,
    CaseIterable
{
    case primary
    case secondary
    case menu
}
