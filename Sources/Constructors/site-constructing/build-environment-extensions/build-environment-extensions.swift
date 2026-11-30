import Foundation
// import ArgumentParser
import Primitives
import Writers

public protocol BuildEnvironmentReturning: Sendable {
    func env() -> BuildEnvironment
}

/// Generation 1 writes each preset build to its own root; other builds
/// have no root there.
public enum Generation1DestinationError: Error, Sendable {
    case unsupported(BuildEnvironment)
}

extension BuildEnvironment {
    /// The three roots generation 1 knows (webs `build`/`buildv2`).
    enum Generation1Destination {
        case local
        case test
        case `public`
    }

    func generation1Destination() throws -> Generation1Destination {
        switch self {
        case .local: return .local
        case .test: return .test
        case .public: return .public
        default: throw Generation1DestinationError.unsupported(self)
        }
    }

    public func target_subdir() -> String {
        self == .test ? identifier.rawValue + "s" : identifier.rawValue
    }

    // public func base_url(for site: Site) throws -> URL {
    public func base_url(for site: any SiteResolvable) throws -> URL {
        let dist_paths = try site.dist()

        switch try generation1Destination() {
        case .local:
            return URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("dist")
            .appendingPathComponent(site.rawValue)

        case .test:
            return URL(fileURLWithPath: dist_paths.test)

        case .public:
            return URL(fileURLWithPath: dist_paths.public)
        }
    }

    public func write(content: String, to url: URL) throws -> Void {
        switch try generation1Destination() {
        case .local:
            try content.write(to: url, atomically: true, encoding: .utf8)

        case .test:
            try content.write(to: url, atomically: true, encoding: .utf8)

        case .public:
            // Safe write with backup + atomic replace
            let opts = SafeWriteOptions(
                // overrideExisting: true,            // allow overwrite in public dist
                existingFilePolicy: .overwrite,
                makeBackupOnOverride: true,        // create a backup before overwriting
                whitespaceOnlyIsBlank: true,       // treat whitespace-only files as blank
                backupSuffix: "_previous_version.bak",
                addTimestampIfBackupExists: true,  // avoid clobbering an existing backup
                createIntermediateDirectories: true,
                atomic: true,
                maxBackupSets: 10
            )
            _ = try SafeFile(url).write(content, options: opts)
        }
    }

    public func pull_assets(for site: any SiteResolvable) throws -> Void {
        switch try generation1Destination() {
        case .test:
            // copy from public → test
            let dist_paths = try site.dist()
            let dstRoot = URL(fileURLWithPath: dist_paths.test, isDirectory: true)
            try syncCopyableResourcesFromPublic(site: site, to: dstRoot, makeBackupsOnOverwrite: false)

        case .local:
            // mirror from public → local build output if you want
            let dstRoot = try self.base_url(for: site)
            try syncCopyableResourcesFromPublic(site: site, to: dstRoot, makeBackupsOnOverwrite: false)
            break

        case .public:
            break
        }
    }
}
