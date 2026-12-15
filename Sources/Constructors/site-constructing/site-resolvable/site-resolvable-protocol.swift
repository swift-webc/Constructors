import Path
import URI

public protocol SiteResolvable: Codable, Sendable, CaseIterable, RawRepresentable where RawValue == String {
    var site_id: String { get }

    func dist() throws -> DistributionPaths
    func copyables_from_public() -> [CopyableResource]
    func site_object() throws -> any SiteObject.Type

    /// The host the site is served on (`docs.hondenmeesters.nl`).
    var host: URI.Host { get }

    /// Where the site is served; defaults to `https` on `host`.
    var origin: URI.Origin { get }

    func compose_address(appending path: StandardPath?) -> String
    func address(for identifier: (any TargetIdentifying)?) -> String

    func root_address() -> String

    // based on per-site directory:
    // case dependendent location, can be overwritten by user implementation
    // defaults to a 'www-<self.rawValue>' name
    func default_working_subdirectory() -> String

    // stronger working directory defaults:
    func default_dist_directory(root: DistributionPathsRoot) throws -> DistributionPaths
}
