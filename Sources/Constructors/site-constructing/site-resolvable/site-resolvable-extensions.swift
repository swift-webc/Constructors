import Foundation
import Path
import PathWeb
import Primitives
import URI

public extension SiteResolvable {
    var site_id: String { rawValue }
}

public extension SiteResolvable {
    var web_root_component: String {
        rawValue.replacingOccurrences(
            of: "_",
            with: "."
        )
    }

    var top_level_domain: String {
        "nl"
    }

    var origin: URI.Origin {
        .https(
            host: .name(
                web_root_component + "." + top_level_domain
            )
        )
    }
}

public extension SiteResolvable {
    /// The absolute address of `path` on this site; `…/index.html` is
    /// addressed as its directory (`…/`). Without a path, the site root.
    func compose_address(
        appending path: StandardPath? = nil
    ) -> String {
        guard let path else {
            return origin.uri(path: URI.Path.root).raw
        }

        var address = origin.uri(path: path).raw

        if address.hasSuffix("/index.html") {
            address.removeLast("index.html".count)
        }

        return address
    }

    func address(
        for identifier: (any TargetIdentifying)? = nil
    ) -> String {
        let path: StandardPath? = identifier?.target().output
        return self.compose_address(appending: path)
    }

    func root_address() -> String {
        return address(for: nil)
    }
}
