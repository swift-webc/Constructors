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
        guard isListed(page) else { return nil }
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

    /// The site itself, for its listed home page: the head's site name and
    /// the canonical base, published by the profile's organization when
    /// there is one. Nil when the page describes a WebSite of its own
    /// (`written`, its JSON-LD).
    static func website(
        for page: Site.Page,
        head: Site.Head,
        written: [String]
    ) -> Graph? {
        guard page.path.isEmpty, isListed(page), !head.siteName.isEmpty else { return nil }
        let described = written.contains { text in
            (try? OrderedJSON.parse(text))?.typedNodes.contains { $0.types.contains("WebSite") } == true
        }
        guard !described else { return nil }
        let root = canonicalBase.absoluteString.hasSuffix("/") ? String(canonicalBase.absoluteString.dropLast()) : canonicalBase.absoluteString
        return Graph([
            WebSite(
                id: root + "/#website",
                name: head.siteName,
                url: root + "/",
                inLanguage: head.language,
                publisher: profile.map { _ in Reference(Site.Profile.organizationID(base: canonicalBase)) }
            ),
        ])
    }
}
