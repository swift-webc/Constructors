import DSL
import Foundation
import HTML

extension StaticDocumentDependencyIntegrator {
    /// The site head plus the page's overrides as nodes at the start of the
    /// head; `lang` on `<html>`. What the page wrote itself is kept and not
    /// repeated: its `<title>`, a `<meta>` with the same `name` or
    /// `property`, a `<link>` with the same `rel` (icon, apple-touch-icon,
    /// manifest). A canonical and a robots meta are never the page's to
    /// write: the canonical is the route on the site's base, robots follows
    /// the page's listing and the build's traits. A page that writes either
    /// fails the build.
    func integrateHead(
        _ site: Site.Head,
        canonicalBase: URL?,
        page: DocumentHead,
        route: SiteRoute,
        packaging: StaticDependencyPackaging,
        into document: inout HTMLDocument
    ) throws {
        func href(_ key: StructuredContent.AssetKey) throws -> String {
            guard let entry = packaging.assets.first(where: { $0.key == key }) else {
                throw ArtifactTreeError.unresolvedLink(.asset(key))
            }
            return entry.path.rendered(asRootPath: true)
        }

        func absolute(_ path: String) -> String? {
            canonicalBase.map {
                $0.absoluteString.trimmingSuffix("/") + path
            }
        }

        let pageTitle = page.title ?? site.siteName
        let title: String
        if let separator = site.titleSeparator, pageTitle != site.siteName {
            title = pageTitle + separator + site.siteName
        } else {
            title = pageTitle
        }

        let canonical = absolute(route.href)
        let image = try (page.image ?? site.image).map { try href($0) }

        let written = document.head.compactMap { $0 as? HTMLElement }

        if written.contains(where: { $0.tag == .link && $0.attrs.value(for: "rel") == "canonical" }) {
            throw StaticDocumentHeadIntegrationError.writtenCanonical(route.href)
        }
        if written.contains(where: { $0.tag == .meta && $0.attrs.value(for: "name")?.lowercased() == "robots" }) {
            throw StaticDocumentHeadIntegrationError.writtenRobots(route.href)
        }
        let writtenMeta = Set(written.filter { $0.tag == .meta }.flatMap { element in
            ["name", "property"].compactMap { element.attrs.value(for: $0) }
        })
        let writtenRel = Set(written.filter { $0.tag == .link }.compactMap { $0.attrs.value(for: "rel") })

        // a description the page wrote also feeds Open Graph
        let writtenDescription = written.first {
            $0.tag == .meta && $0.attrs.value(for: "name") == "description"
        }?.attrs.value(for: "content")
        let description = writtenDescription ?? page.description ?? site.description

        var nodes: HTMLFragment = []

        func append(_ node: any HTMLNode) {
            guard let element = node as? HTMLElement else {
                nodes.append(node)
                return
            }
            switch element.tag {
            case .meta:
                let key = element.attrs.value(for: "name") ?? element.attrs.value(for: "property")
                if let key, writtenMeta.contains(key) { return }
            case .link:
                if let rel = element.attrs.value(for: "rel"), writtenRel.contains(rel) { return }
            default:
                break
            }
            nodes.append(node)
        }

        if !written.contains(where: { $0.tag == .title }) {
            nodes.append(HTML.title(title))
        }

        if let description {
            append(HTML.meta(["name": "description", "content": description]))
        }

        if page.noindex {
            append(HTML.meta(["name": "robots", "content": "noindex"]))
        }

        if let canonical {
            append(HTMLElement(.link, attrs: ["rel": "canonical", "href": canonical], children: []))
        }

        if let markdown = page.markdown {
            nodes.append(HTMLElement(.link, attrs: ["rel": "alternate", "type": "text/markdown", "href": markdown], children: []))
        }

        if site.openGraph {
            append(HTML.meta(["property": "og:type", "content": "website"]))
            append(HTML.meta(["property": "og:site_name", "content": site.siteName]))
            append(HTML.meta(["property": "og:title", "content": pageTitle]))
            if let description {
                append(HTML.meta(["property": "og:description", "content": description]))
            }
            if let canonical {
                append(HTML.meta(["property": "og:url", "content": canonical]))
            }
            let shared = image.flatMap(absolute)
            if let shared {
                append(HTML.meta(["property": "og:image", "content": shared]))
            }
            // X and others read Open Graph for the rest; the card's kind
            // is their own tag (a large image when there is one)
            append(HTML.meta(["name": "twitter:card", "content": shared == nil ? "summary" : "summary_large_image"]))
        }

        if let icon = site.icon {
            append(HTMLElement(.link, attrs: ["rel": "icon", "href": try href(icon)], children: []))
        }

        if let touch = site.appleTouchIcon {
            append(HTMLElement(.link, attrs: ["rel": "apple-touch-icon", "href": try href(touch)], children: []))
        }

        if let manifest = site.manifest {
            append(HTMLElement(.link, attrs: ["rel": "manifest", "href": try href(manifest)], children: []))
        }

        if site.textScale {
            append(HTML.meta(["name": "text-scale", "content": "scale"]))
        }

        if let color = site.themeColor {
            append(HTML.meta(["name": "theme-color", "content": color.hex]))
        }

        // JSON-LD is serialized with `<` escaped (`OrderedJSON`), so
        // the raw text can't close the script early. It goes last in the
        // head: it can be kilobytes, and nothing in the head depends on it.
        let structuredData: HTMLFragment = page.structuredData.map { document in
            HTMLElement(
                .script,
                attrs: ["type": "application/ld+json"],
                children: [HTML.raw(document)]
            )
        }

        // `<meta charset>` must sit within the first 1024 bytes: the page's
        // own goes first, before everything generated here
        let isCharset: (any HTMLNode) -> Bool = { node in
            guard let element = node as? HTMLElement else { return false }
            return element.tag == .meta && element.attrs.value(for: "charset") != nil
        }
        let charset = document.head.filter(isCharset)
        let rest = document.head.filter { !isCharset($0) }
        document.head = charset + nodes + rest + structuredData

        // the site's language replaces one a page wrote (no duplicate `lang`)
        document.attributes.html.set("lang", site.language)
    }
}

private extension String {
    func trimmingSuffix(_ suffix: String) -> String {
        hasSuffix(suffix) ? String(dropLast(suffix.count)) : self
    }
}

public enum StaticDocumentHeadIntegrationError:
    Error,
    Sendable,
    Equatable
{
    /// A page wrote its own `<link rel="canonical">`; the canonical is
    /// derived from the route and the site's base.
    case writtenCanonical(String)
    /// A page wrote its own `<meta name="robots">`; indexing follows the
    /// page's `listing` and the build's `.indexed` trait.
    case writtenRobots(String)
}
