import DSL
import Foundation

public extension Site {
    /// The head every page of a site shares, declared once. The integrator turns
    /// it, plus each page's `DocumentHead`, into `<title>`, meta and link tags;
    /// every URL in it is derived: canonical and Open Graph URLs from the
    /// route and the site's one canonical base (`Site.Declaring.canonicalBase`,
    /// given to the integration policy), icons and images from the asset
    /// catalog.
    struct Head:
        Sendable,
        Equatable
    {
        public var siteName: String
        /// Between the page title and the site name (`Consult · Hondenmeesters`);
        /// nil shows the page title alone. A page titled like the site shows the
        /// site name once.
        public var titleSeparator: String?
        public var description: String?
        /// `lang` on `<html>` (`nl`, `en`). Required: a page without a
        /// language is an accessibility and search problem.
        public var language: String
        public var icon: StructuredContent.AssetKey?
        public var appleTouchIcon: StructuredContent.AssetKey?
        public var manifest: StructuredContent.AssetKey?
        public var themeColor: ThemeColor?
        /// The default Open Graph image.
        public var image: StructuredContent.AssetKey?
        public var openGraph: Bool
        /// `<meta name="text-scale" content="scale">`: the page follows the
        /// OS text size. Safe when no stylesheet sets `font-size` on `html`.
        public var textScale: Bool

        public init(
            siteName: String,
            titleSeparator: String? = " · ",
            description: String? = nil,
            language: String,
            icon: StructuredContent.AssetKey? = nil,
            appleTouchIcon: StructuredContent.AssetKey? = nil,
            manifest: StructuredContent.AssetKey? = nil,
            themeColor: ThemeColor? = nil,
            image: StructuredContent.AssetKey? = nil,
            openGraph: Bool = true,
            textScale: Bool = true
        ) {
            self.siteName = siteName
            self.titleSeparator = titleSeparator
            self.description = description
            self.language = language
            self.icon = icon
            self.appleTouchIcon = appleTouchIcon
            self.manifest = manifest
            self.themeColor = themeColor
            self.image = image
            self.openGraph = openGraph
            self.textScale = textScale
        }

        /// Assets the head links to on every page; they are exported even when
        /// only used assets are.
        public var assets: [StructuredContent.AssetKey] {
            [icon, appleTouchIcon, manifest, image].compactMap { $0 }
        }
    }
}

/// One page's head: overrides of the site defaults.
public struct DocumentHead:
    Sendable,
    Equatable
{
    /// Defaults to the page's title in the page graph.
    public var title: String?
    public var description: String?
    public var image: StructuredContent.AssetKey?
    /// Keep the page out of search indexes.
    public var noindex: Bool
    /// Carry the site profile's JSON-LD (organization, people, services).
    /// The home page always does when the site declares a profile.
    public var organization: Bool
    /// JSON-LD documents rendered as `<script type="application/ld+json">`;
    /// the profile's graph is added here by the site build.
    public var structuredData: [String]
    /// The page's Markdown alternate (`/guide/index.html.md`), linked as
    /// `<link rel="alternate" type="text/markdown">`; set by the site build
    /// for the pages it projects (`Site.Derivations.markdown`).
    public var markdown: String?

    public init(
        title: String? = nil,
        description: String? = nil,
        image: StructuredContent.AssetKey? = nil,
        noindex: Bool = false,
        organization: Bool = false,
        structuredData: [String] = [],
        markdown: String? = nil
    ) {
        self.title = title
        self.description = description
        self.image = image
        self.noindex = noindex
        self.organization = organization
        self.structuredData = structuredData
        self.markdown = markdown
    }

    public var assets: [StructuredContent.AssetKey] {
        [image].compactMap { $0 }
    }
}
