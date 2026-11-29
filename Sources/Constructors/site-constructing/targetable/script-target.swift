import JS
import Path

/// A generated script file: component scripts (from WebComponents, say)
/// written at `output`, so pages load them as one cached file.
public struct ScriptTarget:
    Sendable
{
    public let name: String
    public let scripts: [JSScript]
    public let output: StandardPath

    public init(
        name: String,
        scripts: [JSScript],
        output: StandardPath
    ) {
        self.name = name
        self.scripts = scripts
        self.output = output
    }

    /// The inline sources joined in order; external scripts are skipped,
    /// since a page loads those by URL.
    public var source: String {
        scripts.compactMap { script in
            guard case .inline(let source, _) = script else { return nil }
            return source.rendered_file_content()
        }
        .joined(separator: "\n\n")
    }
}

public extension SiteObject {
    static var scriptTargets: [ScriptTarget] { [] }
}
