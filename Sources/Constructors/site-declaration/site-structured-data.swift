import Foundation
import StructuredData

public extension Site.Declaring {
    /// The structured data a page carries by where it sits and what it is,
    /// from the declaration alone: its breadcrumbs (two levels deep or more
    /// in the menu), the pages it lists (a `.hub`), the service it offers
    /// (from the profile). Listed pages only; nil when there is nothing.
    /// The organization itself is on the home page; these refer to it by
    /// `@id`.
    static func structuredData(
        for page: Site.Page,
        navigation: Site.NavigationTree
    ) -> Graph? {
        guard page.listing == .listed else { return nil }
        let root = canonicalBase.absoluteString.hasSuffix("/") ? String(canonicalBase.absoluteString.dropLast()) : canonicalBase.absoluteString
        var nodes: [any SchemaNode] = []

        let trail = navigation.trail(to: page)
        if trail.count >= 2 {
            let home = (navigation.home?.label ?? "Home", root + "/")
            nodes.append(BreadcrumbList(crumbs: [home] + trail.map { ($0.label, absolute($0.href, base: root)) }))
        }

        if page.kind == .hub, let item = trail.last, !item.children.isEmpty {
            nodes.append(ItemList(name: page.title, urls: item.children.map { ($0.label, absolute($0.href, base: root)) }))
        }

        if let service = profile?.service(on: page, base: canonicalBase) {
            nodes.append(service)
        }

        return nodes.isEmpty ? nil : Graph(nodes)
    }
}
