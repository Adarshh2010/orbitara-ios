import CoreText
import Foundation
import OrbitaraCore
import UIKit

@MainActor enum ShareImageGateway {
    static func render(_ source: ShareCardInput, options: ShareImageOptions) async throws -> Data {
        guard let root = Bundle.main.resourceURL else { throw ShareCardRenderer.Failure.invalid }
        let fonts = ShareCardRenderer.Fonts(display: OrbitaraFont.uiFont(.serif, .regular, size: 1) as CTFont,
            sans: OrbitaraFont.uiFont(.sans, .regular, size: 1) as CTFont, mark: OrbitaraFont.uiFont(.wordmark, .regular, size: 1) as CTFont)
        let logo = UIImage(named: "OrbitaraLogo")?.cgImage
        return try await Task.detached(priority: .userInitiated) {
            if source.isMoon {
                let spec = source.moonSpec(includeNames: options.includeNames)
                let assets = ShareCardRenderer.Assets.load(root: root, names: [], night: true, fonts: fonts, logo: logo, moonAngles: source.moonAngles)
                return try ShareCardRenderer.render(spec, night: true, post: options.post, assets: assets).png
            }
            var input = source
            if input.kind == .reading || input.kind == .journal { input.body = options.words }
            let encoded = try JSONEncoder().encode(input)
            guard let raw = ShareCardPolicy.shared.prepareJson(input: String(decoding: encoded, as: UTF8.self), includeNames: options.includeNames, showDate: options.showDate),
                  let spec = try? JSONDecoder().decode(ShareCardSpec.self, from: Data(raw.utf8)) else { throw ShareCardRenderer.Failure.invalid }
            let assets = ShareCardRenderer.Assets.load(root: root, names: [spec.plate, spec.secondaryPlate], night: options.night, fonts: fonts, logo: logo)
            return try ShareCardRenderer.render(spec, night: options.night, post: options.post, assets: assets).png
        }.value
    }
    static func initialWords(_ input: ShareCardInput) -> String {
        switch input.kind {
        case .reading: ShareCardPolicy.shared.highlight(text: input.body)
        case .journal: ShareCardPolicy.shared.journalExcerpt(text: input.body)
        default: ""
        }
    }
    static func editLimit(_ words: String, journal: Bool) -> String {
        ShareCardPolicy.shared.limitPoints(text: words, limit: journal ? 280 : 4000)
    }
}
