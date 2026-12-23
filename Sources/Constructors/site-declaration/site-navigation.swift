import Foundation
import Primitives

public extension Site {
    /// A site's navigation, declared as the places where it differs from the
    /// plain projection of its pages.
    ///
    /// The projection: every page of the build that is listed and for
    /// everyone (it and its ancestors), nested by path, in declaration order.
    /// The root page is the tree's home; its children are the top level. A
    /// page under an unlisted page hangs under the nearest page that is in.
    /// Unlisted and internal pages are never in it, in any build, so the
    /// test build's menu is the public one.
    ///
    /// The deltas change only presentation: labels, placement, order, where
    /// a page hangs (`move`), external entries, and pages left out with a
    /// reason. URLs don't change: the URL tree stays the addressing, the
    /// navigation tree is the hierarchy people see (and breadcrumbs follow).
    struct Navigation:
        Sendable
    {
        public enum Delta:
            Sendable,
            Hashable
        {
            /// The page's menu label instead of its title.
            case label(Site.Page, String)
            /// Where a top-level item shows on wide screens.
            case place(Site.Page, NavigationPlacement)
            /// Hang the page (with its subtree) under another page; `nil`
            /// is the top level.
            case move(Site.Page, under: Site.Page?)
            /// The first children of `parent` (`nil`: the top level), in
            /// this order; the rest follow in declaration order.
            case order(Site.Page?, [Site.Page])
            /// A link out of the site (a sibling site, say).
            case external(label: String, url: URL, placement: NavigationPlacement, under: Site.Page?)
            /// Leave the page (with its subtree) out, and say why.
            case exclude(Site.Page, because: String)
        }

        public let deltas: [Delta]

        public init(
            _ deltas: [Delta] = []
        ) {
            self.deltas = deltas
        }

        /// The plain projection, no deltas.
        public static let projection = Navigation()
    }

    /// A site's navigation for one build: the projection with the deltas
    /// applied, and what was wrong with the deltas.
    struct NavigationTree:
        Sendable,
        Hashable
    {
        public struct Item:
            Sendable,
            Hashable
        {
            public enum Target:
                Sendable,
                Hashable
            {
                case page(Site.Page)
                case external(URL)
            }

            public let target: Target
            public let label: String
            public let placement: NavigationPlacement
            public let children: [Item]

            public init(
                target: Target,
                label: String,
                placement: NavigationPlacement = .menu,
                children: [Item] = []
            ) {
                self.target = target
                self.label = label
                self.placement = placement
                self.children = children
            }

            public var page: Site.Page? {
                if case .page(let page) = target { return page }
                return nil
            }

            /// The page's href, or the external URL.
            public var href: String {
                switch target {
                case .page(let page): return page.href
                case .external(let url): return url.absoluteString
                }
            }

            /// The generic menu node (Components renders these).
            public var node: NavigationNode {
                NavigationNode(
                    label: label,
                    path: href,
                    children: children.map(\.node),
                    placement: placement
                )
            }
        }

        /// A delta that can't apply (`.invalid`) or no longer changes
        /// anything (`.stale`).
        public struct Issue:
            Sendable,
            Hashable,
            CustomStringConvertible
        {
            public enum Kind:
                String,
                Sendable,
                Hashable
            {
                case invalid
                case stale
            }

            public let kind: Kind
            /// The page the delta names (its href), when it names one.
            public let page: String?
            public let message: String

            public var description: String {
                "\(kind.rawValue)\(page.map { " \($0)" } ?? ""): \(message)"
            }
        }

        /// The root page, when it is in.
        public let home: Item?
        /// The top level.
        public let items: [Item]
        /// Pages left out on purpose, with the reason.
        public let exclusions: [Site.Page: String]
        public let issues: [Issue]

        /// A tree as given: for renderers' tests and previews (a concept page
        /// drawing a site's navigation); a site's own tree comes from
        /// `navigationTree(in:)`.
        public init(
            home: Item? = nil,
            items: [Item],
            exclusions: [Site.Page: String] = [:],
            issues: [Issue] = []
        ) {
            self.home = home
            self.items = items
            self.exclusions = exclusions
            self.issues = issues
        }

        /// The top-level items to the item for `page`; empty when the page
        /// isn't in the tree (unlisted, internal, excluded) or is the home.
        public func trail(
            to page: Site.Page
        ) -> [Item] {
            func search(_ items: [Item], _ path: [Item]) -> [Item]? {
                for item in items {
                    if item.page == page {
                        return path + [item]
                    }
                    if let found = search(item.children, path + [item]) {
                        return found
                    }
                }
                return nil
            }
            return search(items, []) ?? []
        }

        public func item(
            for page: Site.Page
        ) -> Item? {
            trail(to: page).last
        }

        /// The section the page belongs to: its own item when it has
        /// children, otherwise its parent's (nil at the top level without
        /// children, or when the page isn't in).
        public func section(
            of page: Site.Page
        ) -> Item? {
            let trail = trail(to: page)
            guard let own = trail.last else { return nil }
            if !own.children.isEmpty { return own }
            return trail.dropLast().last
        }

        /// The navigation as seen from `page`: everything a renderer needs.
        public func context(
            for page: Site.Page?
        ) -> Site.NavigationContext {
            Site.NavigationContext(
                tree: self,
                current: page,
                trail: page.map { trail(to: $0) } ?? [],
                section: page.flatMap { section(of: $0) }
            )
        }

        /// The menu: the home (when `home` and it is in), then the top level.
        public func structure(
            home includesHome: Bool = true
        ) -> NavigationStructure {
            let homeNode = includesHome ? home.map { [$0.node] } ?? [] : []
            return NavigationStructure(roots: homeNode + items.map(\.node))
        }
    }
}

public extension Site {
    /// The navigation from one page: the tree, the page, its trail and its
    /// section. Data only; how it looks (bar, menu, breadcrumbs, section
    /// links) is up to the renderer a theme picks, so a design language can
    /// change it without touching sites.
    struct NavigationContext:
        Sendable,
        Hashable
    {
        public let tree: NavigationTree
        /// The page being rendered (nil for pages outside the declaration).
        public let current: Site.Page?
        /// The top-level item to the current page's item; empty when the
        /// page isn't in the tree.
        public let trail: [NavigationTree.Item]
        public let section: NavigationTree.Item?

        public init(
            tree: NavigationTree,
            current: Site.Page?,
            trail: [NavigationTree.Item],
            section: NavigationTree.Item?
        ) {
            self.tree = tree
            self.current = current
            self.trail = trail
            self.section = section
        }

        /// Whether `item` is the current page.
        public func isCurrent(
            _ item: NavigationTree.Item
        ) -> Bool {
            item.page != nil && item.page == current
        }

        /// Whether `item` is on the way to the current page (itself
        /// included): its branch is open in a menu.
        public func isInTrail(
            _ item: NavigationTree.Item
        ) -> Bool {
            trail.contains(item)
        }

        /// Breadcrumbs only from two levels deep: on a top-level page they
        /// repeat the title.
        public var showsBreadcrumbs: Bool {
            trail.count >= 2
        }
    }
}

public extension Site.Declaring {
    /// The site's navigation deltas; the plain projection by default.
    static var navigation: Site.Navigation {
        .projection
    }

    /// The navigation for `environment`'s build: the projection of its
    /// pages with the site's deltas (or `navigation`) applied.
    static func navigationTree(
        in environment: BuildEnvironment,
        navigation declared: Site.Navigation? = nil
    ) -> Site.NavigationTree {
        NavigationResolution(
            host: host,
            pages: pages,
            visible: Set(pages(in: environment).map(\.path)),
            listed: Set(pages.filter(isListed).map(\.path))
        )
        .resolve(declared ?? navigation)
    }
}

/// Builds a `Site.NavigationTree`: the projection, then the deltas in order.
private struct NavigationResolution {
    enum Key: Hashable {
        case page([String])
        case external(Int)
    }

    let host: String
    let pages: [Site.Page]
    let visible: Set<[String]>
    let listed: Set<[String]>

    func resolve(
        _ navigation: Site.Navigation
    ) -> Site.NavigationTree {
        let byPath = Dictionary(pages.map { ($0.path, $0) }, uniquingKeysWith: { first, _ in first })
        let declarationIndex = Dictionary(pages.enumerated().map { ($1.path, $0) }, uniquingKeysWith: { first, _ in first })

        // a page is in when it is in the build, listed, and it and its
        // ancestors are for everyone
        func reason(out page: Site.Page) -> String? {
            guard page.host == host, byPath[page.path] == page else {
                return "\(page.href) is not a page of \(host)"
            }
            if !listed.contains(page.path) {
                return "\(page.href) is unlisted"
            }
            for length in 0...page.path.count {
                if byPath[Array(page.path.prefix(length))]?.audience == .internal {
                    return "\(page.href) is internal"
                }
            }
            guard visible.contains(page.path) else {
                return "\(page.href) is not in this build"
            }
            return nil
        }

        let included = pages.filter { reason(out: $0) == nil }
        let includedPaths = Set(included.map(\.path))
        let rootIn = includedPaths.contains([])

        // the projection: parent by path, nearest ancestor that is in;
        // the home's children are the top level (parent nil)
        var parent: [Key: Key?] = [:]
        for page in included where !page.path.isEmpty {
            var length = page.path.count - 1
            while length > 0, !includedPaths.contains(Array(page.path.prefix(length))) {
                length -= 1
            }
            parent[.page(page.path)] = length == 0 ? Key?.none : .page(Array(page.path.prefix(length)))
        }

        var labels: [Key: String] = [:]
        var placements: [Key: NavigationPlacement] = [:]
        var explicitOrder: [Key?: [Key]] = [:]
        var excluded: [Site.Page: String] = [:]
        var externals: [(label: String, url: URL)] = []
        var issues: [Site.NavigationTree.Issue] = []

        func invalid(_ page: Site.Page?, _ message: String) {
            issues.append(.init(kind: .invalid, page: page?.href, message: message))
        }
        func stale(_ page: Site.Page?, _ message: String) {
            issues.append(.init(kind: .stale, page: page?.href, message: message))
        }

        /// The page's key when a delta may name it (in, or the home for a
        /// label); otherwise an issue.
        func member(_ page: Site.Page, _ delta: String) -> Key? {
            if let reason = reason(out: page) {
                invalid(page, "\(delta): \(reason)")
                return nil
            }
            if excluded[page] != nil {
                invalid(page, "\(delta): \(page.href) is excluded")
                return nil
            }
            return .page(page.path)
        }

        func isTopLevel(_ key: Key) -> Bool {
            if case .page(let path) = key, path.isEmpty { return false }
            return parent[key].map { $0 == nil } ?? false
        }

        func ancestors(_ key: Key) -> [Key] {
            var out: [Key] = []
            var current = parent[key] ?? nil
            while let next = current {
                out.append(next)
                current = parent[next] ?? nil
            }
            return out
        }

        func children(_ key: Key?) -> [Key] {
            let all = parent.compactMap { child, of in of == key ? child : nil }
            func defaultRank(_ key: Key) -> Int {
                switch key {
                case .page(let path): return declarationIndex[path] ?? Int.max
                case .external(let index): return pages.count + index
                }
            }
            let explicit = explicitOrder[key] ?? []
            let ordered = explicit.filter { all.contains($0) }
            let rest = all.filter { !ordered.contains($0) }.sorted { defaultRank($0) < defaultRank($1) }
            return ordered + rest
        }

        for delta in navigation.deltas {
            switch delta {
            case .label(let page, let label):
                guard let key = member(page, "label") else { continue }
                if label == page.title {
                    stale(page, "label \"\(label)\" is the page's title")
                } else {
                    labels[key] = label
                }

            case .place(let page, let placement):
                guard let key = member(page, "place") else { continue }
                if page.path.isEmpty {
                    invalid(page, "place: the home has no placement")
                } else if placement == .menu {
                    stale(page, "placement .menu is the default")
                } else {
                    placements[key] = placement
                }

            case .move(let page, let target):
                guard let key = member(page, "move") else { continue }
                if page.path.isEmpty {
                    invalid(page, "move: the home can't move")
                    continue
                }
                var to: Key? = nil
                if let target {
                    guard let targetKey = member(target, "move") else { continue }
                    if targetKey == key || ancestors(targetKey).contains(key) {
                        invalid(page, "move: \(target.href) is inside \(page.href)")
                        continue
                    }
                    to = target.path.isEmpty ? nil : targetKey
                }
                if parent[key] == to {
                    stale(page, "move: \(page.href) is already there")
                } else {
                    parent[key] = to
                }

            case .order(let target, let order):
                var of: Key? = nil
                if let target {
                    guard let targetKey = member(target, "order") else { continue }
                    of = target.path.isEmpty ? nil : targetKey
                }
                let keys = order.compactMap { member($0, "order") }
                guard keys.count == order.count else { continue }
                let current = children(of)
                if let stray = order.first(where: { !current.contains(.page($0.path)) }) {
                    invalid(stray, "order: \(stray.href) is not a child of \(target?.href ?? "the top level")")
                    continue
                }
                let before = current
                explicitOrder[of] = keys
                if children(of) == before {
                    stale(target, "order: already in this order")
                }

            case .external(let label, let url, let placement, let under):
                var to: Key? = nil
                if let under {
                    guard let underKey = member(under, "external") else { continue }
                    to = under.path.isEmpty ? nil : underKey
                }
                let key = Key.external(externals.count)
                externals.append((label, url))
                parent[key] = to
                if placement != .menu { placements[key] = placement }

            case .exclude(let page, let reasonText):
                if page.path.isEmpty {
                    invalid(page, "exclude: the home can't be excluded")
                    continue
                }
                guard member(page, "exclude") != nil else { continue }
                excluded[page] = reasonText
            }
        }

        // excluded pages leave with their subtree
        let excludedKeys = Set(excluded.keys.map { Key.page($0.path) })
        for key in Array(parent.keys) where excludedKeys.contains(key) || ancestors(key).contains(where: excludedKeys.contains) {
            parent[key] = nil
        }

        // placement shows in the bar, so only top-level items carry one
        for (key, placement) in placements.sorted(by: { "\($0.key)" < "\($1.key)" }) where !isTopLevel(key) && parent[key] != nil {
            if case .page(let path) = key, let page = byPath[path] {
                invalid(page, "place: \(placement.rawValue) applies to top-level items only")
            }
            placements[key] = nil
        }

        func item(_ key: Key) -> Site.NavigationTree.Item {
            let target: Site.NavigationTree.Item.Target
            let title: String
            switch key {
            case .page(let path):
                let page = byPath[path]!
                target = .page(page)
                title = page.title
            case .external(let index):
                target = .external(externals[index].url)
                title = externals[index].label
            }
            return .init(
                target: target,
                label: labels[key] ?? title,
                placement: placements[key] ?? .menu,
                children: children(key).map(item)
            )
        }

        let home = rootIn ? byPath[[]].map { root in
            Site.NavigationTree.Item(target: .page(root), label: labels[.page([])] ?? root.title)
        } : nil

        return Site.NavigationTree(
            home: home,
            items: children(nil).map(item),
            exclusions: excluded,
            issues: issues
        )
    }
}
