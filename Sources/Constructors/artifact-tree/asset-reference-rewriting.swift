import Foundation

/// Rewrites references to local assets in rendered HTML and CSS, whatever
/// wrote them (typed constructors, raw strings, hand-written sources). A
/// reference is rewritten only when `resolve` gives it a new spelling; all
/// other bytes stay exactly as they were.
enum AssetReferenceRewriting {
    /// Returns the new spelling for a reference, or nil to leave it.
    typealias Resolve = (String) throws -> String?

    // MARK: references

    /// The content-addressed spelling of `raw`, or nil when it isn't a
    /// reference to a local asset `digest` knows.
    ///
    /// - `base`: the directory relative references resolve against (path
    ///   segments, no leading slash); nil resolves root-relative references
    ///   only.
    /// - `digest`: the digest of the asset at a tree path
    ///   (`assets/css/site.css`), nil when that path has none.
    ///
    /// The digest goes into the reference's own last segment
    /// (`../fonts/a.woff2` → `../fonts/a.<digest>.woff2`), so relative
    /// references stay relative. A query of only `v=` parameters is dropped;
    /// any other query and a fragment are kept. Absolute URLs (any scheme,
    /// `//host`), `#fragment`-only references and directories are left.
    static func reference(
        _ raw: String,
        base: [String]?,
        digest: (String) throws -> String?
    ) throws -> String? {
        guard let start = raw.firstIndex(where: { !$0.isWhitespace }),
              let last = raw.lastIndex(where: { !$0.isWhitespace })
        else {
            return nil
        }

        let core = raw[start...last]

        guard !core.hasPrefix("#"),
              !core.hasPrefix("//"),
              !hasScheme(core)
        else {
            return nil
        }

        var rest = core
        var fragment: Substring = ""
        if let hash = rest.firstIndex(of: "#") {
            fragment = rest[hash...]
            rest = rest[..<hash]
        }

        var query: Substring?
        if let mark = rest.firstIndex(of: "?") {
            query = rest[rest.index(after: mark)...]
            rest = rest[..<mark]
        }

        let written = String(rest)
        guard !written.isEmpty,
              !written.hasSuffix("/"),
              !written.contains("\\")
        else {
            return nil
        }

        let decoded = written.removingPercentEncoding ?? written
        var segments: [String]
        if decoded.hasPrefix("/") {
            segments = []
        } else if let base {
            segments = base
        } else {
            return nil
        }

        for part in decoded.split(separator: "/", omittingEmptySubsequences: true) {
            if part == "." {
                continue
            }
            if part == ".." {
                guard !segments.isEmpty else {
                    return nil
                }
                segments.removeLast()
                continue
            }
            segments.append(String(part))
        }

        guard !segments.isEmpty,
              let digest = try digest(segments.joined(separator: "/"))
        else {
            return nil
        }

        var rewritten = inserting(digest, into: written)
        if let query, !isVersionOnly(query) {
            rewritten += "?" + query
        }
        rewritten += fragment

        return String(raw[..<start]) + rewritten + String(raw[raw.index(after: last)...])
    }

    /// `dir/name.ext` → `dir/name.<digest>.ext`; a name without an extension
    /// (or a dotfile) gets the digest at its end.
    static func inserting(
        _ digest: String,
        into path: String
    ) -> String {
        let nameStart = path.lastIndex(of: "/").map { path.index(after: $0) } ?? path.startIndex
        let name = path[nameStart...]

        if let dot = name.lastIndex(of: "."), dot != name.startIndex {
            return String(path[..<dot]) + "." + digest + String(path[dot...])
        }

        return path + "." + digest
    }

    /// `https:`, `data:`, `mailto:`, `blob:`: a scheme before any `/`, `?`
    /// or `#`.
    private static func hasScheme(
        _ reference: Substring
    ) -> Bool {
        guard let first = reference.first, first.isASCII, first.isLetter else {
            return false
        }

        for character in reference.dropFirst() {
            if character == ":" {
                return true
            }
            guard character.isASCII,
                  character.isLetter || character.isNumber || character == "+" || character == "-" || character == "."
            else {
                return false
            }
        }

        return false
    }

    /// `v=1.2.3` (or several `v` parameters, or nothing): the site-wide
    /// version a content-addressed path replaces.
    private static func isVersionOnly(
        _ query: Substring
    ) -> Bool {
        query
            .replacingOccurrences(of: "&amp;", with: "&")
            .split(separator: "&", omittingEmptySubsequences: true)
            .allSatisfy { $0 == "v" || $0.hasPrefix("v=") }
    }

    // MARK: CSS

    /// `url(...)` references (quoted or not) and `@import "..."` strings,
    /// outside comments. Nil when nothing changed.
    static func css(
        _ css: [UInt8],
        resolve: Resolve
    ) throws -> [UInt8]? {
        var edits: [Edit] = []
        let n = css.count
        var i = 0
        var importing = false

        func rewrite(_ range: Range<Int>) throws {
            guard !range.isEmpty else {
                return
            }
            let raw = String(decoding: css[range], as: UTF8.self)
            if let replacement = try resolve(raw) {
                edits.append(.init(range: range, bytes: Array(replacement.utf8)))
            }
        }

        while i < n {
            let c = css[i]

            if c == .slash, i + 1 < n, css[i + 1] == .star {
                i = (find([.star, .slash], in: css, from: i + 2) ?? n - 2) + 2
                continue
            }

            if c == .doubleQuote || c == .singleQuote {
                let end = stringEnd(css, from: i)
                if importing, end < n {
                    try rewrite((i + 1)..<end)
                }
                importing = false
                i = end + 1
                continue
            }

            if c == .at {
                var j = i + 1
                while j < n, isIdentifier(css[j]) {
                    j += 1
                }
                importing = lowercased(css[(i + 1)..<j]) == "import"
                i = j
                continue
            }

            if (c | 0x20) == UInt8(ascii: "u"),
               i + 4 <= n,
               lowercased(css[i..<(i + 4)]) == "url(",
               i == 0 || !isIdentifier(css[i - 1])
            {
                var j = i + 4
                while j < n, isSpace(css[j]) {
                    j += 1
                }

                if j < n, css[j] == .doubleQuote || css[j] == .singleQuote {
                    let end = stringEnd(css, from: j)
                    if end < n {
                        try rewrite((j + 1)..<end)
                    }
                    i = (find([.closeParen], in: css, from: min(end + 1, n)) ?? n - 1) + 1
                } else {
                    guard let close = find([.closeParen], in: css, from: j) else {
                        break
                    }
                    var end = close
                    while end > j, isSpace(css[end - 1]) {
                        end -= 1
                    }
                    try rewrite(j..<end)
                    i = close + 1
                }

                importing = false
                continue
            }

            if c == .semicolon || c == .openBrace {
                importing = false
            }

            i += 1
        }

        return edits.isEmpty ? nil : apply(edits, to: css)
    }

    // MARK: HTML

    /// The elements and attributes whose values are references.
    private enum AttributeKind {
        case url
        case srcset
        case style
        case path
    }

    private static let sourceElements: Set<String> = [
        "script", "img", "source", "video", "audio", "track", "embed", "input",
    ]

    /// Elements whose content is text, not markup: skipped to their end tag.
    private static let rawTextElements: Set<String> = [
        "script", "style", "textarea", "title", "xmp", "noembed", "noframes",
    ]

    private static func kind(
        of attribute: String,
        on element: String
    ) -> AttributeKind? {
        switch (element, attribute) {
        case ("link", "href"):
            return .url
        case (_, "src") where sourceElements.contains(element):
            return .url
        case ("video", "poster"):
            return .url
        case ("img", "srcset"), ("source", "srcset"), ("link", "imagesrcset"):
            return .srcset
        case (_, "style"):
            return .style
        case ("meta", "content"):
            return .path
        default:
            return nil
        }
    }

    /// Rewrites asset references in a rendered HTML document:
    /// - `href` on `link` (stylesheets, icons, preloads), `src` on `script`,
    ///   `img`, `source`, `video`, `audio`, `track`, `embed`, `input`, and
    ///   `poster` on `video`, through `url`;
    /// - every candidate of `srcset` (`img`, `source`) and `imagesrcset`
    ///   (`link`), through `url`;
    /// - `url()` in `style` attributes and `<style>` blocks, through `url`;
    /// - a root-relative `content` on `<meta>` (not `og:`/`twitter:`
    ///   metadata), through `root`.
    ///
    /// `url` resolves relative references against the page; once a `<base>`
    /// element appears, later references go through `root` instead.
    /// Comments, `<script>` bodies and other raw text are left as they are;
    /// script bodies are handed to `script`. Nil when nothing changed.
    static func html(
        _ html: [UInt8],
        url: @escaping Resolve,
        root: @escaping Resolve,
        script: ([UInt8]) -> Void
    ) throws -> [UInt8]? {
        var edits: [Edit] = []
        let n = html.count
        var i = 0
        var page = url

        while i < n {
            guard html[i] == .lessThan, i + 1 < n else {
                i += 1
                continue
            }

            let next = html[i + 1]

            if next == .bang, i + 3 < n, html[i + 2] == .dash, html[i + 3] == .dash {
                i = (find([.dash, .dash, .greaterThan], in: html, from: i + 4) ?? n - 3) + 3
                continue
            }

            if next == .bang || next == .question || next == .slash {
                i = (find([.greaterThan], in: html, from: i + 2) ?? n - 1) + 1
                continue
            }

            guard isLetter(next) else {
                i += 1
                continue
            }

            // the start tag
            var j = i + 1
            while j < n, !isSpace(html[j]), html[j] != .greaterThan, html[j] != .slash {
                j += 1
            }
            let element = lowercased(html[(i + 1)..<j])

            var attributes: [(name: String, value: Range<Int>)] = []
            while j < n {
                while j < n, isSpace(html[j]) || html[j] == .slash {
                    j += 1
                }
                guard j < n else {
                    break
                }
                if html[j] == .greaterThan {
                    j += 1
                    break
                }

                let nameStart = j
                while j < n, !isSpace(html[j]), html[j] != .equals, html[j] != .greaterThan {
                    j += 1
                }
                let name = lowercased(html[nameStart..<j])

                while j < n, isSpace(html[j]) {
                    j += 1
                }
                guard j < n, html[j] == .equals else {
                    continue
                }
                j += 1
                while j < n, isSpace(html[j]) {
                    j += 1
                }
                guard j < n else {
                    break
                }

                if html[j] == .doubleQuote || html[j] == .singleQuote {
                    let quote = html[j]
                    let start = j + 1
                    var end = start
                    while end < n, html[end] != quote {
                        end += 1
                    }
                    attributes.append((name, start..<end))
                    j = min(end + 1, n)
                } else {
                    let start = j
                    while j < n, !isSpace(html[j]), html[j] != .greaterThan {
                        j += 1
                    }
                    attributes.append((name, start..<j))
                }
            }

            func value(_ name: String) -> String? {
                attributes.first { $0.name == name }.map {
                    decodeEntities(String(decoding: html[$0.value], as: UTF8.self))
                }
            }

            let social = element == "meta"
                && [value("property"), value("name")].contains { name in
                    guard let name = name?.lowercased() else { return false }
                    return name.hasPrefix("og:") || name.hasPrefix("twitter:")
                }

            for attribute in attributes {
                guard let kind = kind(of: attribute.name, on: element) else {
                    continue
                }

                let decoded = decodeEntities(String(decoding: html[attribute.value], as: UTF8.self))
                let rewritten: String?

                switch kind {
                case .url:
                    rewritten = try page(decoded)
                case .srcset:
                    rewritten = try srcset(decoded, resolve: page)
                case .style:
                    rewritten = try css(Array(decoded.utf8), resolve: page)
                        .map { String(decoding: $0, as: UTF8.self) }
                case .path:
                    let trimmed = decoded.trimmingCharacters(in: .whitespaces)
                    if social || !trimmed.hasPrefix("/") {
                        rewritten = nil
                    } else {
                        rewritten = try root(decoded)
                    }
                }

                if let rewritten, rewritten != decoded {
                    edits.append(.init(range: attribute.value, bytes: Array(encodeAttribute(rewritten).utf8)))
                }
            }

            if element == "base", value("href") != nil {
                page = root
            }

            i = j

            if rawTextElements.contains(element) {
                let close = findEndTag(element, in: html, from: j) ?? n
                let body = Array(html[j..<close])

                if element == "style", let rewritten = try css(body, resolve: page) {
                    edits.append(.init(range: j..<close, bytes: rewritten))
                } else if element == "script", !body.isEmpty {
                    script(body)
                }

                i = close
            }
        }

        return edits.isEmpty ? nil : apply(edits, to: html)
    }

    /// Each candidate URL of a `srcset`, descriptors kept. Nil when nothing
    /// changed.
    static func srcset(
        _ value: String,
        resolve: Resolve
    ) throws -> String? {
        let bytes = Array(value.utf8)
        let n = bytes.count
        var edits: [Edit] = []
        var i = 0

        while i < n {
            while i < n, isSpace(bytes[i]) || bytes[i] == .comma {
                i += 1
            }
            let start = i
            while i < n, !isSpace(bytes[i]) {
                i += 1
            }
            var end = i
            while end > start, bytes[end - 1] == .comma {
                end -= 1
            }
            if end > start, let replacement = try resolve(String(decoding: bytes[start..<end], as: UTF8.self)) {
                edits.append(.init(range: start..<end, bytes: Array(replacement.utf8)))
            }
            if end < i {
                continue
            }

            var depth = 0
            while i < n {
                if bytes[i] == .openParen {
                    depth += 1
                } else if bytes[i] == .closeParen {
                    depth -= 1
                } else if bytes[i] == .comma, depth <= 0 {
                    break
                }
                i += 1
            }
        }

        return edits.isEmpty ? nil : String(decoding: apply(edits, to: bytes), as: UTF8.self)
    }

    // MARK: entities

    /// Character references in an attribute value: `&amp;`, `&lt;`, `&gt;`,
    /// `&quot;`, `&apos;`, `&#39;`, `&#x27;`. Others are left.
    static func decodeEntities(
        _ value: String
    ) -> String {
        guard value.contains("&") else {
            return value
        }

        var out = ""
        var rest = Substring(value)

        while let amp = rest.firstIndex(of: "&") {
            out += rest[..<amp]
            let tail = rest[amp...]

            guard let semicolon = tail.prefix(12).firstIndex(of: ";") else {
                out += "&"
                rest = tail.dropFirst()
                continue
            }

            let name = tail[tail.index(after: amp)..<semicolon]
            let character: Character?
            switch name {
            case "amp": character = "&"
            case "lt": character = "<"
            case "gt": character = ">"
            case "quot": character = "\""
            case "apos": character = "'"
            default:
                if name.hasPrefix("#x") || name.hasPrefix("#X") {
                    character = UInt32(name.dropFirst(2), radix: 16).flatMap(Unicode.Scalar.init).map(Character.init)
                } else if name.hasPrefix("#") {
                    character = UInt32(name.dropFirst(), radix: 10).flatMap(Unicode.Scalar.init).map(Character.init)
                } else {
                    character = nil
                }
            }

            if let character {
                out.append(character)
                rest = tail[tail.index(after: semicolon)...]
            } else {
                out += "&"
                rest = tail.dropFirst()
            }
        }

        return out + rest
    }

    /// The HTML library's attribute escaping (`html-escape.swift`).
    static func encodeAttribute(
        _ value: String
    ) -> String {
        var out = ""
        out.reserveCapacity(value.count)
        for character in value {
            switch character {
            case "&": out += "&amp;"
            case "<": out += "&lt;"
            case ">": out += "&gt;"
            case "\"": out += "&quot;"
            case "'": out += "&#39;"
            default: out.append(character)
            }
        }
        return out
    }

    // MARK: bytes

    struct Edit {
        let range: Range<Int>
        let bytes: [UInt8]
    }

    /// `edits` are in order and don't overlap.
    private static func apply(
        _ edits: [Edit],
        to bytes: [UInt8]
    ) -> [UInt8] {
        var out: [UInt8] = []
        out.reserveCapacity(bytes.count + edits.count * 16)
        var position = 0
        for edit in edits {
            out.append(contentsOf: bytes[position..<edit.range.lowerBound])
            out.append(contentsOf: edit.bytes)
            position = edit.range.upperBound
        }
        out.append(contentsOf: bytes[position...])
        return out
    }

    private static func find(
        _ needle: [UInt8],
        in bytes: [UInt8],
        from start: Int
    ) -> Int? {
        guard !needle.isEmpty, start <= bytes.count - needle.count else {
            return nil
        }
        var i = start
        while i <= bytes.count - needle.count {
            if bytes[i] == needle[0] {
                var matched = true
                for k in 1..<needle.count where bytes[i + k] != needle[k] {
                    matched = false
                    break
                }
                if matched {
                    return i
                }
            }
            i += 1
        }
        return nil
    }

    /// The `<` of `</element` (any case) at or after `start`.
    private static func findEndTag(
        _ element: String,
        in bytes: [UInt8],
        from start: Int
    ) -> Int? {
        let name = Array(element.utf8)
        var i = start
        while let open = find([.lessThan, .slash], in: bytes, from: i) {
            let nameStart = open + 2
            if nameStart + name.count <= bytes.count,
               lowercased(bytes[nameStart..<(nameStart + name.count)]) == element,
               nameStart + name.count == bytes.count
                   || !isIdentifier(bytes[nameStart + name.count])
            {
                return open
            }
            i = open + 2
        }
        return nil
    }

    /// The index of the quote closing the CSS string opened at `start`
    /// (escapes skipped), or `bytes.count` when it isn't closed.
    private static func stringEnd(
        _ bytes: [UInt8],
        from start: Int
    ) -> Int {
        let quote = bytes[start]
        var k = start + 1
        while k < bytes.count {
            if bytes[k] == .backslash {
                k += 2
                continue
            }
            if bytes[k] == quote || bytes[k] == .newline {
                return k
            }
            k += 1
        }
        return bytes.count
    }

    private static func lowercased(
        _ bytes: ArraySlice<UInt8>
    ) -> String {
        String(decoding: bytes.map { isUpper($0) ? $0 | 0x20 : $0 }, as: UTF8.self)
    }

    private static func isSpace(_ byte: UInt8) -> Bool {
        byte == .space || byte == .tab || byte == .newline || byte == .carriageReturn || byte == .formFeed
    }

    private static func isUpper(_ byte: UInt8) -> Bool {
        byte >= UInt8(ascii: "A") && byte <= UInt8(ascii: "Z")
    }

    private static func isLetter(_ byte: UInt8) -> Bool {
        isUpper(byte) || (byte >= UInt8(ascii: "a") && byte <= UInt8(ascii: "z"))
    }

    private static func isIdentifier(_ byte: UInt8) -> Bool {
        isLetter(byte)
            || (byte >= UInt8(ascii: "0") && byte <= UInt8(ascii: "9"))
            || byte == .dash
            || byte == UInt8(ascii: "_")
            || byte >= 0x80
    }
}

private extension UInt8 {
    static let space = UInt8(ascii: " ")
    static let tab = UInt8(ascii: "\t")
    static let newline = UInt8(ascii: "\n")
    static let carriageReturn = UInt8(ascii: "\r")
    static let formFeed: UInt8 = 0x0c
    static let slash = UInt8(ascii: "/")
    static let backslash = UInt8(ascii: "\\")
    static let star = UInt8(ascii: "*")
    static let at = UInt8(ascii: "@")
    static let dash = UInt8(ascii: "-")
    static let bang = UInt8(ascii: "!")
    static let question = UInt8(ascii: "?")
    static let equals = UInt8(ascii: "=")
    static let comma = UInt8(ascii: ",")
    static let semicolon = UInt8(ascii: ";")
    static let lessThan = UInt8(ascii: "<")
    static let greaterThan = UInt8(ascii: ">")
    static let doubleQuote = UInt8(ascii: "\"")
    static let singleQuote = UInt8(ascii: "'")
    static let openParen = UInt8(ascii: "(")
    static let closeParen = UInt8(ascii: ")")
    static let openBrace = UInt8(ascii: "{")
}
