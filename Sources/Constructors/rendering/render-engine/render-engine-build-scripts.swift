import Foundation
import Writers

extension RenderEngine {
    /// Writes the site object's generated script files.
    public func buildScripts() throws {
        for target in context.site_object.scriptTargets {
            let url = target.output.url(base: context.baseURL)

            do {
                _ = try FileWriter(url).write(
                    target.source,
                    encoding: .utf8,
                    options: .overwriteWithoutBackup
                )
            } catch {
                throw RenderingError.writeFailed(url: url, underlying: error)
            }

            stderr(
                """
                wrote \(context.site.rawValue)/\(target.name) script
                    → \(url.path)

                """
            )
        }
    }
}
