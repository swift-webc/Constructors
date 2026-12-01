import CSS
import Constructors
import DSL
import Foundation
import HTML
import Path
import TestFlows

extension ConstructorsFlowSuite {
    static let artifactContentAddressing =
        TestFlow(
            "artifact-content-addressing",
            title:
                "Assets get content-addressed paths next to their plain ones, and HTML and CSS references follow",
            tags: [
                "constructors",
                "artifact-tree",
                "content-addressing",
                "cache",
            ]
        ) {
            Step(
                "SHA-256 matches the standard vectors"
            ) {
                try Expect.equal(
                    ArtifactDigest.sha256Hex(Data()),
                    "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
                    "content-addressing.sha256.empty"
                )
                try Expect.equal(
                    ArtifactDigest.sha256Hex(Data("abc".utf8)),
                    "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
                    "content-addressing.sha256.abc"
                )
                try Expect.equal(
                    ArtifactDigest.sha256Hex(Data("abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq".utf8)),
                    "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1",
                    "content-addressing.sha256.two-blocks"
                )
                try Expect.equal(
                    ArtifactDigest.sha256Hex(Data("abc".utf8), length: 10),
                    "ba7816bf8f",
                    "content-addressing.sha256.prefix"
                )
            }

            Step(
                "off by default: no content-addressed entries, HTML as rendered"
            ) {
                let tree = try ContentAddressingFixture.tree()

                try Expect.true(tree.contentAddressing == nil, "content-addressing.off.report")
                try Expect.true(tree.entries.allSatisfy { $0.addressing == .plain }, "content-addressing.off.plain")
                try Expect.equal(
                    try ContentAddressingFixture.text(tree, "index.html"),
                    ContentAddressingFixture.indexHTML,
                    "content-addressing.off.html"
                )
            }

            Step(
                "a stylesheet or script added as text (generated) is an asset by its extension"
            ) {
                var tree = ArtifactTree()
                let page = HTMLDocument(
                    attributes: .empty,
                    head: [
                        HTML.title("Generated"),
                        HTML.link(.stylesheet(href: "/assets/css/merged.css?v=0.3.0")),
                    ],
                    body: [
                        HTML.script(src: "/assets/js/runtime.js?v=0.3.0", defer: true),
                    ]
                )
                try tree.add(.document(page), as: .document(try SiteRoute(parsingPath: "/")))
                try tree.add(.text("body { color: red; }\n"), as: .text(StandardPath(rawPath: "assets/css/merged.css")))
                try tree.add(.text("console.log(1);\n"), as: .text(StandardPath(rawPath: "assets/js/runtime.js")))
                try tree.add(.text("User-agent: *\n"), as: .text(StandardPath(rawPath: "robots.txt")))

                let report = try tree.addressAssetsByContent()
                let css = try Expect.notNil(report.paths["/assets/css/merged.css"], "content-addressing.text-css")
                let js = try Expect.notNil(report.paths["/assets/js/runtime.js"], "content-addressing.text-js")
                try Expect.true(report.paths["/robots.txt"] == nil, "content-addressing.text-robots-plain")

                let html = try ContentAddressingFixture.text(tree, "index.html")
                try Expect.true(html.contains("href=\"\(css)\""), "content-addressing.text-css-reference")
                try Expect.true(html.contains("src=\"\(js)\""), "content-addressing.text-js-reference")
                try Expect.true(!html.contains("?v="), "content-addressing.text-version-dropped")
            }

            Step(
                "assets get a hashed entry next to the plain one, marked content-addressed"
            ) {
                var tree = try ContentAddressingFixture.tree()
                let plainCount = tree.entries.count
                let report = try tree.addressAssetsByContent()

                try Expect.equal(
                    report.paths.keys.sorted(),
                    [
                        "/assets/css/fonts.css",
                        "/assets/css/print.css",
                        "/assets/css/site.css",
                        "/assets/fonts/body.woff2",
                        "/assets/images/dynamic.png",
                        "/assets/images/logo.png",
                        "/assets/images/logo@2x.png",
                        "/assets/images/unrelated.webp",
                        "/assets/js/app.js",
                    ],
                    "content-addressing.assets"
                )
                try Expect.equal(tree.entries.count, plainCount + report.paths.count, "content-addressing.additional")

                let logo = try ContentAddressingFixture.digest(tree, "assets/images/logo.png")
                try Expect.equal(report.paths["/assets/images/logo.png"], "/assets/images/logo.\(logo).png", "content-addressing.path-form")
                try Expect.equal(logo.count, 10, "content-addressing.digest-length")

                for (plain, hashed) in report.paths {
                    let plainEntry = try Expect.notNil(
                        tree.entries.first { $0.path.rendered(asRootPath: true) == plain },
                        "content-addressing.plain-kept \(plain)"
                    )
                    let hashedEntry = try Expect.notNil(
                        tree.entries.first { $0.path.rendered(asRootPath: true) == hashed },
                        "content-addressing.hashed-served \(hashed)"
                    )
                    try Expect.equal(plainEntry.addressing, .plain, "content-addressing.plain-mark \(plain)")
                    try Expect.true(hashedEntry.isContentAddressed, "content-addressing.hashed-mark \(hashed)")
                    try Expect.equal(
                        hashedEntry.key,
                        .file(StandardPath(rawPath: String(hashed.dropFirst()))),
                        "content-addressing.hashed-key \(hashed)"
                    )
                    try Expect.true(
                        hashed.contains(ArtifactDigest.sha256Hex(try tree.bytes(for: hashedEntry.key), length: 10)),
                        "content-addressing.digest-of-served-bytes \(hashed)"
                    )
                }

                // binaries and scripts: hashed as they are
                try Expect.equal(
                    try ContentAddressingFixture.bytes(tree, "assets/images/logo.\(logo).png"),
                    try ContentAddressingFixture.bytes(tree, "assets/images/logo.png"),
                    "content-addressing.binary-bytes"
                )
                let app = try ContentAddressingFixture.digest(tree, "assets/js/app.js")
                try Expect.equal(
                    try ContentAddressingFixture.text(tree, "assets/js/app.\(app).js"),
                    ContentAddressingFixture.appJS,
                    "content-addressing.script-not-rewritten"
                )

                // pages, text and manifests keep their URL and have no copy
                for path in ["/index.html", "/guide/index.html", "/robots.txt", "/sitemap.xml", "/site.webmanifest"] {
                    try Expect.true(report.paths[path] == nil, "content-addressing.no-copy \(path)")
                }
                try Expect.true(
                    tree.entries.filter(\.isContentAddressed).allSatisfy { ["css", "js", "woff2", "png", "webp"].contains(String($0.path.rendered(asRootPath: false).split(separator: ".").last ?? "")) },
                    "content-addressing.only-assets"
                )
                try Expect.equal(try ContentAddressingFixture.text(tree, "robots.txt"), ContentAddressingFixture.robots, "content-addressing.robots-untouched")
                try Expect.equal(try ContentAddressingFixture.text(tree, "sitemap.xml"), ContentAddressingFixture.sitemap, "content-addressing.sitemap-untouched")
                try Expect.equal(try ContentAddressingFixture.text(tree, "site.webmanifest"), ContentAddressingFixture.manifest, "content-addressing.manifest-untouched")
            }

            Step(
                "CSS: url() and @import rewritten before hashing; the plain stylesheet unchanged"
            ) {
                var tree = try ContentAddressingFixture.tree()
                try tree.addressAssetsByContent()

                let font = try ContentAddressingFixture.digest(tree, "assets/fonts/body.woff2")
                let logo = try ContentAddressingFixture.digest(tree, "assets/images/logo.png")
                let fonts = try ContentAddressingFixture.digest(tree, "assets/css/fonts.css")
                let css = try ContentAddressingFixture.text(tree, "assets/css/fonts.\(fonts).css")

                try Expect.equal(
                    css,
                    ContentAddressingFixture.fontsCSS
                        .replacingOccurrences(of: "url(\"../fonts/body.woff2\")", with: "url(\"../fonts/body.\(font).woff2\")")
                        .replacingOccurrences(of: "url('/assets/fonts/body.woff2?v=2#iefix')", with: "url('/assets/fonts/body.\(font).woff2#iefix')")
                        .replacingOccurrences(of: "url( /assets/images/logo.png )", with: "url( /assets/images/logo.\(logo).png )"),
                    "content-addressing.css.rewritten"
                )
                try Expect.true(css.contains("/* url(/assets/images/logo.png) */"), "content-addressing.css.comment")
                try Expect.true(css.contains("url(data:image/png;base64,AAAA)"), "content-addressing.css.data")
                try Expect.true(css.contains("url(https://cdn.example.com/a.png)"), "content-addressing.css.absolute")
                try Expect.true(css.contains("url(/assets/images/missing.png)"), "content-addressing.css.missing")
                try Expect.equal(
                    try ContentAddressingFixture.text(tree, "assets/css/fonts.css"),
                    ContentAddressingFixture.fontsCSS,
                    "content-addressing.css.plain-unchanged"
                )

                // @import, string and url() forms
                let print = try ContentAddressingFixture.digest(tree, "assets/css/print.css")
                try Expect.equal(
                    try ContentAddressingFixture.text(tree, "assets/css/print.\(print).css"),
                    "@import \"fonts.\(fonts).css\";\n@import url(fonts.\(fonts).css) print;\n",
                    "content-addressing.css.import"
                )

                // the structured site stylesheet: rendered, then rewritten
                let site = try ContentAddressingFixture.digest(tree, "assets/css/site.css")
                let siteCSS = try ContentAddressingFixture.text(tree, "assets/css/site.\(site).css")
                try Expect.true(siteCSS.contains("../images/logo.\(logo).png"), "content-addressing.css.structured")
            }

            Step(
                "HTML references rewritten, ?v= dropped; absolute, data:, fragments, metadata and unknown paths untouched"
            ) {
                var tree = try ContentAddressingFixture.tree()
                try tree.addressAssetsByContent()

                let fonts = try ContentAddressingFixture.digest(tree, "assets/css/fonts.css")
                let font = try ContentAddressingFixture.digest(tree, "assets/fonts/body.woff2")
                let logo = try ContentAddressingFixture.digest(tree, "assets/images/logo.png")
                let logo2x = try ContentAddressingFixture.digest(tree, "assets/images/logo@2x.png")
                let app = try ContentAddressingFixture.digest(tree, "assets/js/app.js")
                let html = try ContentAddressingFixture.text(tree, "index.html")

                let expected = ContentAddressingFixture.indexHTML
                    .replacingOccurrences(of: "href=\"/assets/css/fonts.css?v=1.2.3\"", with: "href=\"/assets/css/fonts.\(fonts).css\"")
                    .replacingOccurrences(of: "href=\"assets/fonts/body.woff2\"", with: "href=\"assets/fonts/body.\(font).woff2\"")
                    .replacingOccurrences(of: "imagesrcset=\"/assets/images/logo.png 1x, /assets/images/logo@2x.png 2x\"", with: "imagesrcset=\"/assets/images/logo.\(logo).png 1x, /assets/images/logo@2x.\(logo2x).png 2x\"")
                    .replacingOccurrences(of: "name=\"msapplication-TileImage\" content=\"/assets/images/logo.png\"", with: "name=\"msapplication-TileImage\" content=\"/assets/images/logo.\(logo).png\"")
                    .replacingOccurrences(of: "<style>.hero { background: url(\"/assets/images/logo.png\"); }</style>", with: "<style>.hero { background: url(\"/assets/images/logo.\(logo).png\"); }</style>")
                    .replacingOccurrences(of: "src=\"/assets/js/app.js?v=1.2.3\"", with: "src=\"/assets/js/app.\(app).js\"")
                    .replacingOccurrences(of: "<img src=\"assets/images/logo.png\" srcset=\"/assets/images/logo.png 1x, assets/images/logo@2x.png 2x\"", with: "<img src=\"assets/images/logo.\(logo).png\" srcset=\"/assets/images/logo.\(logo).png 1x, assets/images/logo@2x.\(logo2x).png 2x\"")
                    .replacingOccurrences(of: "style=\"background-image: url(&#39;/assets/images/logo.png&#39;)\"", with: "style=\"background-image: url(&#39;/assets/images/logo.\(logo).png&#39;)\"")
                    .replacingOccurrences(of: "<img src=/assets/images/logo.png?v=3&amp;w=2 alt=x>", with: "<img src=/assets/images/logo.\(logo).png?v=3&amp;w=2 alt=x>")

                try Expect.equal(html, expected, "content-addressing.html.rewritten")

                // what stays as written
                for kept in [
                    "href=\"https://cdn.example.com/x.css\"",
                    "href=\"https://www.example.org/assets/images/logo.png\"",
                    "href=\"/site.webmanifest?v=1.2.3\"",
                    "property=\"og:image\" content=\"/assets/images/logo.png\"",
                    "const inline = \"/assets/images/logo.png\";",
                    "<!-- <img src=\"/assets/images/logo.png\"> -->",
                    "src=\"data:image/png;base64,AAAA\"",
                    "src=\"/assets/images/missing.png\"",
                    "href=\"#top\"",
                    "<a href=\"/assets/images/logo.png\">",
                    "src=\"//cdn.example.com/y.png\"",
                ] {
                    try Expect.true(html.contains(kept), "content-addressing.html.kept \(kept)")
                }

                // a typed document: relative to its own directory, attribute escaping kept
                let guide = try ContentAddressingFixture.text(tree, "guide/index.html")
                try Expect.true(guide.contains("src=\"../assets/images/logo.\(logo).png\""), "content-addressing.html.typed-relative")
                try Expect.true(guide.contains("url(&#39;../assets/images/logo.\(logo).png&#39;)"), "content-addressing.html.typed-escaped")
                try Expect.true(guide.contains("url(/assets/fonts/body.\(font).woff2)"), "content-addressing.html.typed-style")
                try Expect.true(!guide.contains("logo.png"), "content-addressing.html.typed-complete")

                // every rewritten reference resolves in the tree
                let served = Set(tree.entries.map { $0.path.rendered(asRootPath: true) })
                for hashed in [fonts, font, logo, logo2x, app] {
                    try Expect.true(served.contains { $0.contains(".\(hashed).") }, "content-addressing.html.resolves \(hashed)")
                }
            }

            Step(
                "deterministic: the same input gives the same paths and bytes"
            ) {
                var first = try ContentAddressingFixture.tree()
                var second = try ContentAddressingFixture.tree()
                let a = try first.addressAssetsByContent()
                let b = try second.addressAssetsByContent()

                try Expect.equal(a, b, "content-addressing.stable.report")
                try Expect.equal(
                    first.entries.map { $0.path.rendered(asRootPath: false) },
                    second.entries.map { $0.path.rendered(asRootPath: false) },
                    "content-addressing.stable.paths"
                )
                for entry in first.entries {
                    try Expect.equal(try first.bytes(for: entry.key), try second.bytes(for: entry.key), "content-addressing.stable.bytes \(entry.key)")
                }

                // a second run changes nothing
                let entries = first.entries.count
                try Expect.equal(try first.addressAssetsByContent(), a, "content-addressing.idempotent.report")
                try Expect.equal(first.entries.count, entries, "content-addressing.idempotent.entries")
            }

            Step(
                "a changed font changes its stylesheet's hash, not unrelated assets"
            ) {
                var before = try ContentAddressingFixture.tree(font: "font-v1")
                var after = try ContentAddressingFixture.tree(font: "font-v2")
                let a = try before.addressAssetsByContent()
                let b = try after.addressAssetsByContent()

                for changed in ["/assets/fonts/body.woff2", "/assets/css/fonts.css", "/assets/css/print.css"] {
                    try Expect.true(a.paths[changed] != b.paths[changed], "content-addressing.change.follows \(changed)")
                }
                for same in ["/assets/images/logo.png", "/assets/images/logo@2x.png", "/assets/images/unrelated.webp", "/assets/js/app.js", "/assets/css/site.css"] {
                    try Expect.equal(a.paths[same], b.paths[same], "content-addressing.change.unrelated \(same)")
                }
                try Expect.true(
                    try ContentAddressingFixture.text(before, "index.html") != ContentAddressingFixture.text(after, "index.html"),
                    "content-addressing.change.html"
                )
            }

            Step(
                "assets named only in scripts are reported"
            ) {
                var tree = try ContentAddressingFixture.tree()
                let report = try tree.addressAssetsByContent()

                try Expect.equal(report.scriptOnly, ["/assets/images/dynamic.png"], "content-addressing.script-only")
            }
        }
}

enum ContentAddressingFixture {
    static let fontsCSS = """
        @font-face { font-family: Body; src: url("../fonts/body.woff2") format("woff2"), url('/assets/fonts/body.woff2?v=2#iefix'); }
        /* url(/assets/images/logo.png) */
        .hero { background: url( /assets/images/logo.png ); }
        .dot { background: url(data:image/png;base64,AAAA); }
        .cdn { background: url(https://cdn.example.com/a.png); }
        .gone { background: url(/assets/images/missing.png); }

        """

    static let appJS = "fetch('/assets/images/dynamic.png'); const s = '/assets/css/fonts.css';\n"
    static let robots = "User-agent: *\nSitemap: https://www.example.org/sitemap.xml\n"
    static let sitemap = "<urlset><url><loc>https://www.example.org/assets/images/logo.png</loc></url></urlset>\n"
    static let manifest = "{\"icons\":[{\"src\":\"/assets/images/logo.png\"}]}\n"

    static let indexHTML = """
        <!doctype html>
        <html><head>
        <link rel="stylesheet" href="/assets/css/fonts.css?v=1.2.3">
        <link rel="preload" href="assets/fonts/body.woff2" as="font" crossorigin>
        <link rel="stylesheet" href="https://cdn.example.com/x.css">
        <link rel="icon" href="https://www.example.org/assets/images/logo.png">
        <link rel="manifest" href="/site.webmanifest?v=1.2.3">
        <link rel="preload" as="image" imagesrcset="/assets/images/logo.png 1x, /assets/images/logo@2x.png 2x">
        <meta property="og:image" content="/assets/images/logo.png">
        <meta name="msapplication-TileImage" content="/assets/images/logo.png">
        <style>.hero { background: url("/assets/images/logo.png"); }</style>
        <script src="/assets/js/app.js?v=1.2.3" defer></script>
        <script>const inline = "/assets/images/logo.png";</script>
        </head><body>
        <!-- <img src="/assets/images/logo.png"> -->
        <img src="assets/images/logo.png" srcset="/assets/images/logo.png 1x, assets/images/logo@2x.png 2x" alt="">
        <img src="data:image/png;base64,AAAA" alt="">
        <img src="/assets/images/missing.png" alt="">
        <img src="//cdn.example.com/y.png" alt="">
        <img src=/assets/images/logo.png?v=3&amp;w=2 alt=x>
        <div style="background-image: url(&#39;/assets/images/logo.png&#39;)"></div>
        <a href="#top">top</a>
        <a href="/assets/images/logo.png">plain link</a>
        </body></html>

        """

    /// A small site: hand-written sources (`.file`), a typed document and
    /// stylesheet, and root text files.
    static func tree(
        font: String = "font-v1"
    ) throws -> ArtifactTree {
        var tree = ArtifactTree()

        let guide = HTMLDocument(
            attributes: .empty,
            head: [
                HTML.title("Guide"),
                HTML.style(".a { background: url(/assets/fonts/body.woff2); }"),
            ],
            body: [
                HTML.img(src: "../assets/images/logo.png", alt: "", ["style": "background: url('../assets/images/logo.png')"]),
            ]
        )
        try tree.add(.document(guide), as: .document(try SiteRoute(parsingPath: "/guide")))
        try tree.add(
            .stylesheet(
                CSSStyleSheet(
                    rules: [
                        CSS.rule("body", CSS.decl("background", "url('../images/logo.png')")),
                    ]
                )
            ),
            as: .stylesheet(.site)
        )

        let files: [(String, Data)] = [
            ("index.html", Data(indexHTML.utf8)),
            ("assets/fonts/body.woff2", Data(font.utf8)),
            ("assets/images/logo.png", Data([0x89, 0x50, 0x4e, 0x47, 1])),
            ("assets/images/logo@2x.png", Data([0x89, 0x50, 0x4e, 0x47, 2])),
            ("assets/images/unrelated.webp", Data("webp".utf8)),
            ("assets/images/dynamic.png", Data([0x89, 0x50, 0x4e, 0x47, 3])),
            ("assets/css/fonts.css", Data(fontsCSS.utf8)),
            ("assets/css/print.css", Data("@import \"fonts.css\";\n@import url(fonts.css) print;\n".utf8)),
            ("assets/js/app.js", Data(appJS.utf8)),
            ("site.webmanifest", Data(manifest.utf8)),
        ]
        for (path, bytes) in files {
            let ext = String(path.split(separator: ".").last ?? "")
            try tree.add(.asset(.bytes(bytes, extension: ext)), as: .file(StandardPath(rawPath: path)))
        }

        try tree.add(.text(robots), as: .text(StandardPath(rawPath: "robots.txt")))
        try tree.add(.text(sitemap), as: .text(StandardPath(rawPath: "sitemap.xml")))

        return tree
    }

    /// The bytes served at `path`.
    static func bytes(
        _ tree: ArtifactTree,
        _ path: String
    ) throws -> Data {
        let entry = try Expect.notNil(
            tree.entries.first { $0.path.rendered(asRootPath: false) == path },
            "content-addressing.entry \(path)"
        )
        return try tree.bytes(for: entry.key)
    }

    static func text(
        _ tree: ArtifactTree,
        _ path: String
    ) throws -> String {
        String(decoding: try bytes(tree, path), as: UTF8.self)
    }

    /// The digest in the content-addressed path of `plain`.
    static func digest(
        _ tree: ArtifactTree,
        _ plain: String
    ) throws -> String {
        let hashed = try Expect.notNil(
            tree.contentAddressing?.paths["/" + plain],
            "content-addressing.hashed \(plain)"
        )
        let name = hashed.split(separator: "/").last!
        let parts = name.split(separator: ".")
        return String(parts[parts.count - 2])
    }
}
