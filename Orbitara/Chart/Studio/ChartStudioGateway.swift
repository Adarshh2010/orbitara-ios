import CoreGraphics
import CoreText
import Foundation
import ImageIO
import OrbitaraCore
import SwiftUI
import UIKit

nonisolated struct StudioPreparedData: Sendable {
    let chart: ChartSnapshot
    let record: ChartBirthRecord
    let catalog: StudioCatalog
}
nonisolated private enum StudioPreparation {
    static func calculate(_ input: ChartBirthInput, place: String, poster: Bool) -> StudioPreparedData? {
        guard let year = Int32(input.year), let month = Int32(exactly: input.month), let day = Int32(exactly: input.day) else { return nil }
        let latitude = input.latitude.map { KotlinDouble(double: $0) }, longitude = input.longitude.map { KotlinDouble(double: $0) }
        let chart: ChartSnapshot?
        if poster {
            chart = ChartStudioPolicy.shared.posterChartJson(name: input.name, year: year, month: month, day: day,
                time24: input.time, zoneId: input.zone, latitude: latitude, longitude: longitude)
                .flatMap { try? JSONDecoder().decode(ChartSnapshot.self, from: Data($0.utf8)) }
        } else { chart = ChartSnapshotBridge.calculate(input) }
        guard let chart,
              let raw = ChartStudioPolicy.shared.birthRecordJson(name: input.name, year: year, month: Int32(input.month), day: Int32(input.day),
                time24: input.time, zoneId: input.zone, place: place, latitude: latitude, longitude: longitude, strictPoster: poster),
              let record = try? JSONDecoder().decode(ChartBirthRecord.self, from: Data(raw.utf8)),
              let catalog = try? JSONDecoder().decode(StudioCatalog.self, from: Data(ChartStudioPolicy.shared.catalogJson().utf8)) else { return nil }
        return StudioPreparedData(chart: chart, record: record, catalog: catalog)
    }
}

@MainActor final class ChartStudioGateway {
    let owner: String
    let mode: ChartStudioMode
    let profile: UserProfile
    private(set) var data: StudioPreparedData?
    private var prepared: PreparedPersonalReport?
    private var writing: WrittenReportModel?
    private var generation = UUID()
    private var cachedCard: (options: ChartStudioOptions, data: Data)?

    init(profile: UserProfile, mode: ChartStudioMode, owner: String) { self.profile = profile; self.mode = mode; self.owner = owner }
    func cancel() { generation = UUID(); writing?.cancel(); writing = nil; cachedCard = nil }
    private var matches: Bool { owner == AuthService.shared.accountKey }

    func load() async -> StudioPreparedData? {
        let epoch = generation, input = ChartBirthInput(profile), place = profile.birthPlace, poster = mode == .poster
        let result = await Task.detached(priority: .userInitiated) { StudioPreparation.calculate(input, place: place, poster: poster) }.value
        guard matches, generation == epoch, !Task.isCancelled else { return nil }
        data = result
        return result
    }

    func access() async -> NatalArtifactAccess {
        guard matches, AuthService.shared.isSignedIn else { return .locked }
        if await AccountState.shared.refresh() {
            guard matches else { return .unavailable }
            return ChartStudioPolicy.shared.canExportNatal(signedIn: AuthService.shared.isSignedIn, sameAccount: matches,
                natalUnlocked: AccountState.shared.natalChartUnlocked, isPro: AccountState.shared.isPremium) ? .owned : .locked
        }
        // RevenueCat's account-bound, cached durable entitlement permits the owned artifact
        // offline. A successful newer server denial above always wins over that cache.
        await PurchaseService.shared.bind(uid: owner)
        await PurchaseService.shared.refreshCustomer()
        guard matches else { return .unavailable }
        return PurchaseService.shared.hasNatalChartAccess ? .owned : .unavailable
    }

    private var fonts: ChartPosterWriter.Fonts {
        .init(serif: OrbitaraFont.uiFont(.serif, .regular, size: 1) as CTFont,
              sans: OrbitaraFont.uiFont(.sans, .regular, size: 1) as CTFont,
              mark: OrbitaraFont.uiFont(.wordmark, .regular, size: 1) as CTFont)
    }
    private func spec(_ options: ChartStudioOptions) throws -> ChartPosterSpec {
        guard let data, let page = data.catalog.sizes.first(where: { $0.id == options.page }),
              let stock = data.catalog.stocks.first(where: { $0.id == options.stock }) else { throw ChartPosterWriter.Failure.invalidFacts }
        return ChartPosterSpec(chart: data.chart, record: data.record, page: page, stock: stock)
    }
    func proof(_ options: ChartStudioOptions) async throws -> Data {
        guard matches, let data else { throw ChartPosterWriter.Failure.invalidFacts }
        if mode == .poster {
            let spec = try spec(options), fonts = fonts, logo = UIImage(named: "OrbitaraLogo")?.cgImage
            return try await Task.detached(priority: .userInitiated) { try StudioRaster.poster(spec, fonts: fonts, logo: logo) }.value
        }
        if let cachedCard, cachedCard.options == options { return cachedCard.data }
        var wheel: UIImage?
        if mode == .natalCard {
            guard let stock = data.catalog.stocks.first(where: { $0.id == (options.night ? "Midnight" : "Ivory") }),
                  let rendered = StudioRaster.wheel(data.chart, stock: stock, font: fonts.serif) else { throw ChartPosterWriter.Failure.cannotCreate }
            wheel = rendered
        }
        let reference = data.record.note == nil ? nil : data.record.sunLabel == "SUN AT NOON"
            ? "Noon reference · Birth details incomplete" : "Birth details incomplete · Rising unavailable"
        let artwork = ChartShareArtwork(chart: data.chart, name: data.record.name, wallpaper: mode == .wallpaper,
                                       night: options.night, includeName: options.includeName, wheel: wheel, reference: reference)
        let renderer = ImageRenderer(content: artwork)
        renderer.scale = 3; renderer.proposedSize = ProposedViewSize(width: 360, height: 640)
        guard let image = renderer.uiImage, let cg = image.cgImage, cg.width == 1080, cg.height == 1920 else { throw ChartPosterWriter.Failure.cannotCreate }
        let selected = mode != .wallpaper && options.post ? cg.cropping(to: CGRect(x: 0, y: 240, width: 1080, height: 1350)) : cg
        guard let selected, let png = UIImage(cgImage: selected).pngData() else { throw ChartPosterWriter.Failure.cannotCreate }
        cachedCard = (options, png)
        return png
    }

    func export(_ options: ChartStudioOptions) async throws -> ChartArtifact {
        let epoch = generation
        guard matches else { throw ReportPDF.Failure.accountChanged }
        if mode != .poster { return .png(try await proof(options)) }
        guard await access() == .owned, matches else { throw ReportPDF.Failure.accountChanged }
        if prepared == nil { prepared = await PreparedPersonalReport.prepare(profile: profile, kind: .natal) }
        guard let prepared, generation == epoch, matches, !Task.isCancelled else { throw ChartPosterWriter.Failure.invalidFacts }
        var document = ReportArchive.load(key: prepared.key, uid: owner)?.document
        if document == nil {
            let model = WrittenReportModel(prepared)
            writing = model
            await model.checkStatus() // Explicit Download action: owned writing, then local library fallback.
            guard generation == epoch, matches, !Task.isCancelled else { throw ReportPDF.Failure.accountChanged }
            if model.canExport { document = model.document }
            writing = nil
        }
        guard await access() == .owned, matches, generation == epoch, !Task.isCancelled else { throw ReportPDF.Failure.accountChanged }
        guard let full = document ?? prepared.document(prose: nil), full.reportKind == .natal, full.isComplete,
              let folder = ReportArchive.exportFolder(uid: owner) else { throw ChartPosterWriter.Failure.invalidFacts }
        let spec = try spec(options), fonts = fonts, logo = UIImage(named: "OrbitaraLogo")?.cgImage
        let stock = spec.stock
        let style = ReportPDFWriter.Style(title: OrbitaraFont.uiFont(.serif, .regular, size: 40) as CTFont,
            heading: OrbitaraFont.uiFont(.serif, .regular, size: 27) as CTFont,
            body: OrbitaraFont.uiFont(.note, .regular, size: 12) as CTFont,
            italic: OrbitaraFont.uiFont(.note, .regular, size: 12, italic: true) as CTFont,
            caption: OrbitaraFont.uiFont(.sans, .medium, size: 9) as CTFont,
            ink: ArtifactColor.make(stock.ink), muted: ArtifactColor.make(stock.subtle),
            gold: ArtifactColor.make(stock.accent), paper: ArtifactColor.make(stock.paper))
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("Orbitara-Natal-\(options.page)-\(UUID()).pdf")
        do {
            _ = try await Task.detached(priority: .userInitiated) {
                try ChartPosterWriter.write(spec, document: full, to: url, fonts: fonts, reportStyle: style, logo: logo)
            }.value
            guard matches, generation == epoch, !Task.isCancelled else { throw ReportPDF.Failure.accountChanged }
            try FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: url.path)
            // The first natal PDF also goes to the reader's email (ReportMailer), once per report.
            await ReportMailer.sendOnce(pdf: url, title: full.title, key: prepared.key, uid: owner)
            return .pdf(url)
        } catch { try? FileManager.default.removeItem(at: url); throw error }
    }
    func dispose(_ artifact: ChartArtifact) {
        if case .pdf(let url) = artifact { try? FileManager.default.removeItem(at: url) }
    }
}

nonisolated enum StudioRaster {
    static func poster(_ spec: ChartPosterSpec, fonts: ChartPosterWriter.Fonts, logo: CGImage?) throws -> Data {
        let scale = 700 / spec.page.bounds.width, height = Int(spec.page.bounds.height * scale)
        guard let context = CGContext(data: nil, width: 700, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { throw ChartPosterWriter.Failure.cannotCreate }
        context.translateBy(x: 0, y: CGFloat(height)); context.scaleBy(x: scale, y: -scale)
        try ChartPosterWriter.draw(spec, in: context, fonts: fonts, logo: logo)
        guard let image = context.makeImage() else { throw ChartPosterWriter.Failure.cannotCreate }
        let buffer = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(buffer, "public.png" as CFString, 1, nil) else { throw ChartPosterWriter.Failure.cannotCreate }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw ChartPosterWriter.Failure.cannotCreate }
        return buffer as Data
    }
    static func wheel(_ chart: ChartSnapshot, stock: StudioCatalog.Stock, font: CTFont) -> UIImage? {
        guard let context = CGContext(data: nil, width: 800, height: 800, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.translateBy(x: 0, y: 800); context.scaleBy(x: 1, y: -1)
        let bodies = chart.planets.map { WheelBody(name: $0.name, longitude: $0.longitude, isRetrograde: $0.retrograde, house: $0.house ?? 0) }
        VectorNatalWheel.draw(context, layout: WheelLayout(bodies: bodies, ascendant: chart.ascendant, aspects: chart.wheelLines,
            center: CGPoint(x: 400, y: 400), radius: 340), stock: stock, font: font)
        return context.makeImage().map { UIImage(cgImage: $0) }
    }
}
