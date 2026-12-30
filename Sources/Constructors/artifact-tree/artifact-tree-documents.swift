import HTML

public extension ArtifactTree {
    /// Changes every page of a finished tree in place (same paths). Before
    /// `addressAssetsByContent()`, which rewrites what the pages refer to.
    mutating func updateDocuments(
        _ change: (inout HTMLDocument) throws -> Void
    ) rethrows {
        for index in entries.indices {
            let entry = entries[index]
            guard case .document(var document) = entry.artifact else { continue }
            try change(&document)
            entries[index] = Entry(
                key: entry.key,
                path: entry.path,
                artifact: .document(document),
                addressing: entry.addressing,
                rewritten: nil
            )
        }
        cache = ArtifactBytesCache()
    }
}
