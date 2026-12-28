import Foundation
import HTML

/// A page's body, rendered as soon as it was made. Holding every page's node
/// tree until a site is complete costs about twice the pages themselves
/// (cynology.org: 595 MB of nodes for 290 MB of HTML), so the build keeps the
/// text, what the build rules read, and a way to make the nodes again.
///
/// It stands as the one node of `HTMLDocument.body`; scripts and the
/// inspector are appended after it. A reader that needs the elements asks for
/// `HTMLDocument.unsealed()`.
final class SealedBody: HTMLNode, @unchecked Sendable {
    /// What the build rules read (`Site.Declaring.evaluate`).
    let reading: BodyReading

    private let options: HTMLRenderOptions
    private let make: @Sendable () throws -> HTMLFragment
    private let lock = NSLock()
    private var html: String?

    init(
        _ body: HTMLFragment,
        options: HTMLRenderOptions,
        make: @escaping @Sendable () throws -> HTMLFragment
    ) {
        self.reading = BodyReading(body)
        self.options = options
        self.make = make
        self.html = Self.render(body, options: options, indent: Self.indent(options))
    }

    /// The nodes, made again.
    func nodes() throws -> HTMLFragment {
        try make()
    }

    /// Forgets the text once the page's final bytes are kept elsewhere.
    func release() {
        lock.lock()
        defer { lock.unlock() }
        html = nil
    }

    var isReleased: Bool {
        lock.lock()
        defer { lock.unlock() }
        return html == nil
    }

    func render(
        options: HTMLRenderOptions,
        indent: Int
    ) -> String {
        lock.lock()
        let kept = html
        lock.unlock()

        if let kept, indent == Self.indent(self.options), Self.same(options, self.options) {
            return kept
        }
        // another style, or released: `Artifact.bytes` unseals a released
        // body first, where a failure can be thrown
        guard let nodes = try? make() else {
            return "<!-- this page's body could not be made again -->"
        }
        return Self.render(nodes, options: options, indent: indent)
    }

    /// Where a document's body nodes sit: `<html>`, `<body>`, node.
    private static func indent(
        _ options: HTMLRenderOptions
    ) -> Int {
        options.indentStep * 2
    }

    private static func render(
        _ nodes: HTMLFragment,
        options: HTMLRenderOptions,
        indent: Int
    ) -> String {
        nodes.map { $0.render(options: options, indent: indent) }.joined()
    }

    private static func same(
        _ a: HTMLRenderOptions,
        _ b: HTMLRenderOptions
    ) -> Bool {
        let order: Bool
        switch (a.attributeOrder, b.attributeOrder) {
        case (.preserve, .preserve), (.ranked, .ranked): order = true
        default: order = false
        }
        return order
            && a.indentation == b.indentation
            && a.newlineSeparated == b.newlineSeparated
            && a.indentStep == b.indentStep
            && a.ensureTrailingNewline == b.ensureTrailingNewline
    }
}

public extension HTMLDocument {
    /// The document with its elements: a page of a built `ArtifactTree` keeps
    /// its body as text, and this makes the body's nodes again. Any other
    /// document as it is.
    func unsealed() throws -> HTMLDocument {
        guard body.contains(where: { $0 is SealedBody }) else {
            return self
        }
        var document = self
        document.body = try body.flatMap { node -> HTMLFragment in
            guard let sealed = node as? SealedBody else {
                return [node]
            }
            return try sealed.nodes()
        }
        return document
    }
}

extension HTMLDocument {
    /// The document with its body rendered now under `options` and its nodes
    /// let go; `make` makes them again.
    func sealed(
        options: HTMLRenderOptions,
        make: @escaping @Sendable () throws -> HTMLFragment
    ) -> HTMLDocument {
        guard !body.isEmpty else {
            return self
        }
        var document = self
        document.body = [SealedBody(body, options: options, make: make)]
        return document
    }

    var sealedBodies: [SealedBody] {
        body.compactMap { $0 as? SealedBody }
    }
}

/// What the build rules read from a body, without keeping its elements.
struct BodyReading: Sendable {
    private(set) var headings = 0
    /// The inspector's panel is somewhere in it.
    private(set) var hasInspector = false
    /// Paths of the root-relative links, in order, without query and
    /// fragment. One string: a site's pages hold hundreds of thousands.
    private var packedLinks = ""
    /// Addresses only our own network or machine can open.
    private(set) var internalAddresses: [String] = []
    /// What the page's `UnpublishedNode`s say is still open.
    private(set) var pending: [String] = []

    init(
        _ nodes: HTMLFragment
    ) {
        for node in nodes {
            if let sealed = node as? SealedBody {
                add(sealed.reading)
            } else {
                read(node)
            }
        }
    }

    var links: [String] {
        packedLinks.split(separator: "\n").map(String.init)
    }

    private mutating func add(
        _ other: BodyReading
    ) {
        headings += other.headings
        hasInspector = hasInspector || other.hasInspector
        packedLinks += other.packedLinks
        internalAddresses += other.internalAddresses
        pending += other.pending
    }

    private mutating func read(
        _ node: any HTMLNode
    ) {
        if let unpublished = node as? any UnpublishedNode {
            pending.append(unpublished.pending)
            return
        }
        if let raw = node as? HTMLRaw, raw.html.contains(UnpublishedMark.attribute) {
            pending.append("a note written into raw markup")
        }
        // the inspector's panel is not the page's content or its links
        if let element = node as? HTMLElement {
            if element.attrs.value(for: Site.Inspection.marker) != nil {
                hasInspector = true
                return
            }
            if element.tag == .h1 {
                headings += 1
            }
            if element.tag == .a,
               let raw = element.attrs.value(for: "href"),
               raw.hasPrefix("/"), !raw.hasPrefix("//")
            {
                let target = raw.prefix { $0 != "#" && $0 != "?" }
                if !target.isEmpty {
                    packedLinks += target
                    packedLinks += "\n"
                }
            }
            for name in InternalAddress.attributes {
                if let value = element.attrs.value(for: name), InternalAddress.matches(value) {
                    internalAddresses.append(value)
                }
            }
            for child in element.children {
                read(child)
            }
        } else {
            for child in HTMLWalk.wrapped(node) {
                read(child)
            }
        }
    }
}
