import Path
import URI

public protocol SiteResolvable: Codable, Sendable, CaseIterable, RawRepresentable where RawValue == String {
    var site_id: String { get }

    func dist() throws -> DistributionPaths
    func copyables_from_public() -> [CopyableResource]
    func site_object() throws -> any SiteObject.Type

    /// The host name without its top-level domain (`docs.hondenmeesters`).
    var web_root_component: String { get }

    /// The top-level domain, without a dot (`nl`, `co.uk`).
    var top_level_domain: String { get }

    /// Where the site is served (`https://docs.hondenmeesters.nl`).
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
