import Primitives

public extension ResolvedPageGraph {
    /// Project this coherent semantic graph into one build environment.
    ///
    /// A resolved page exists in the projection only when:
    ///
    /// - the page itself is visible in the environment; and
    /// - every resolved ancestor is visible in the environment.
    ///
    /// Projection does not perform graph resolution or reconstruct routes.
    ///
    /// This lower-level graph operation has no site-level reference
    /// declarations, so the resulting `SiteProjection` intentionally contains
    /// an empty projected-reference collection. Use `DeclaredSite` when
    /// semantic site relationships must participate in the full lifecycle.
    func project(
        in environment:
            BuildEnvironment
    ) -> SiteProjection<Page> {
        let pages =
            pages
                .filter { page in
                    page
                        .page
                        .isVisible(
                            in:
                                environment
                        )
                    && page
                        .ancestors
                        .allSatisfy { ancestor in
                            ancestor
                                .isVisible(
                                    in:
                                        environment
                                )
                        }
                }
                .map { page in
                    PageProjection(
                        resolvedPage:
                            page
                    )
                }

        return
            SiteProjection(
                environment:
                    environment,
                pages:
                    pages,
                references:
                    []
            )
    }
}
