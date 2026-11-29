import CSS
import DSL
import Foundation
import HTML
import JS

public extension ReusableComponentNodes {
    /// These nodes as a page of the site pipeline: head and body in one
    /// document, each stylesheet and script a contribution named by its
    /// content (equal sheets on different pages share one identity).
    /// What lets components written for the bundle pipeline render as
    /// `Site.Declaring` pages. `deferredScripts` loads authored scripts
    /// after parsing (`defer`), as the bundle pipeline's script files did.
    func pageOutput(
        attributes: HTMLDocumentAttributes = .empty,
        deferredScripts: Bool = false,
        head documentHead: DocumentHead = .init(),
        assets: [StructuredContent.AssetKey] = []
    ) -> PageRenderOutput {
        PageRenderOutput(
            document: HTMLDocument(
                attributes: attributes,
                head: head,
                body: body
            ),
            styles: CSSContributions(
                stylesheets.map { sheet in
                    CSSContribution(
                        identifier: CSSContributionIdentifier(
                            "sheet-" + ArtifactPathProfile.shortHash(Data(sheet.render().utf8))
                        ),
                        content: CSSContributionSet(
                            units: sheet.rules.map { .block(.rule($0)) }
                                + sheet.keyframes.map { .block(.keyframes($0)) }
                                + sheet.media.map { .block(.media($0)) }
                        )
                    )
                }
            ),
            scripts: JSContributions(
                scripts.map { script in
                    let script = deferredScripts ? Self.deferred(script) : script
                    return JSContribution(
                        identifier: JSContributionIdentifier(
                            "script-" + ArtifactPathProfile.shortHash(Data(String(describing: script).utf8))
                        ),
                        script: script
                    )
                }
            ),
            assets: assets,
            head: documentHead
        )
    }

    private static func deferred(
        _ script: JSScript
    ) -> JSScript {
        guard case .inline(let source, var attributes) = script,
              attributes.kind == .classic,
              !attributes.async_loading
        else {
            return script
        }

        attributes.defer_loading = true
        return .inline(source, attributes: attributes)
    }
}
