import CoreGraphics
import CoreText
import Foundation

nonisolated enum ChartPosterWriter {
    struct Fonts: @unchecked Sendable { let serif: CTFont; let sans: CTFont; let mark: CTFont }
    enum Failure: Error { case invalidFacts, cannotFitText, cannotCreate }

    static func write(_ spec: ChartPosterSpec, document: ReportDocument, to url: URL, fonts: Fonts, reportStyle: ReportPDFWriter.Style, logo: CGImage?) throws -> Int {
        guard spec.valid, document.reportKind == .natal,
              document.subject?.split(whereSeparator: \.isWhitespace).joined(separator: " ") == spec.record.name.split(whereSeparator: \.isWhitespace).joined(separator: " ") else { throw Failure.invalidFacts }
        return try ReportPDFWriter.write(document, to: url, style: reportStyle, cover: { context in
            var bounds = spec.page.bounds
            let data = NSData(bytes: &bounds, length: MemoryLayout<CGRect>.size)
            context.beginPDFPage([kCGPDFContextMediaBox as String: data] as CFDictionary)
            context.saveGState(); context.translateBy(x: 0, y: bounds.height); context.scaleBy(x: 1, y: -1)
            try draw(spec, in: context, fonts: fonts, logo: logo)
            context.restoreGState(); context.endPDFPage()
        })
    }

    /// The proof and PDF use this exact top-left-coordinate drawing function.
    static func draw(_ spec: ChartPosterSpec, in context: CGContext, fonts: Fonts, logo: CGImage?) throws {
        guard spec.valid else { throw Failure.invalidFacts }
        let w = spec.page.bounds.width, h = spec.page.bounds.height
        let paper = ArtifactColor.make(spec.stock.paper), ink = ArtifactColor.make(spec.stock.ink)
        let accent = ArtifactColor.make(spec.stock.accent), subtle = ArtifactColor.make(spec.stock.subtle)
        context.setFillColor(paper); context.fill(spec.page.bounds)
        if !spec.stock.isLight {
            var seed: UInt64 = 42
            func random() -> CGFloat { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return CGFloat(seed >> 40) / CGFloat(1 << 24) }
            for _ in 0..<190 {
                context.setFillColor(CGColor(gray: 1, alpha: 0.12 + random() * 0.35))
                let x = random() * w, y = random() * h, r = h * (0.0006 + random() * 0.0011)
                context.fillEllipse(in: CGRect(x: x, y: y, width: r * 2, height: r * 2))
            }
        }
        func text(_ words: String, y: CGFloat, size: CGFloat, font: CTFont, color: CGColor, tracking: CGFloat = 0, maxWidth: CGFloat? = nil) throws {
            let budget = maxWidth ?? w * 0.84
            var actualSize = size
            var line: CTLine
            var width: Double
            repeat {
                let face = CTFontCreateCopyWithAttributes(font, actualSize, nil, nil)
                line = CTLineCreateWithAttributedString(NSAttributedString(string: words, attributes: [
                    NSAttributedString.Key(kCTFontAttributeName as String): face,
                    NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
                    NSAttributedString.Key(kCTLigatureAttributeName as String): 0,
                    NSAttributedString.Key(kCTKernAttributeName as String): actualSize * tracking]))
                width = CTLineGetTypographicBounds(line, nil, nil, nil)
                if width <= budget { break }
                actualSize *= 0.94
            } while actualSize >= h * 0.006
            guard width <= budget else { throw Failure.cannotFitText }
            context.saveGState(); context.translateBy(x: w / 2 - width / 2, y: y); context.scaleBy(x: 1, y: -1)
            context.textMatrix = .identity; context.textPosition = .zero; CTLineDraw(line, context); context.restoreGState()
        }
        func rule(y: CGFloat, from: CGFloat, to: CGFloat, width: CGFloat) {
            context.setStrokeColor(accent); context.setLineWidth(width)
            context.move(to: CGPoint(x: from, y: y)); context.addLine(to: CGPoint(x: to, y: y)); context.strokePath()
        }
        try text("THE NATAL CHART", y: h * 0.07, size: h * 0.0135, font: fonts.serif, color: accent, tracking: 0.42)
        try text(spec.record.name, y: h * 0.112, size: h * 0.038, font: fonts.serif, color: ink, maxWidth: w * 0.8)
        rule(y: h * 0.142, from: w * 0.455, to: w * 0.545, width: h * 0.0012)
        let bodies = spec.chart.planets.map { WheelBody(name: $0.name, longitude: $0.longitude, isRetrograde: $0.retrograde, house: $0.house ?? 0) }
        let layout = WheelLayout(bodies: bodies, ascendant: spec.chart.ascendant, aspects: spec.chart.wheelLines,
            center: CGPoint(x: w / 2, y: h * 0.4), radius: w * 0.31 / 1.06)
        VectorNatalWheel.draw(context, layout: layout, stock: spec.stock, font: fonts.serif)
        let labels = [spec.record.sunLabel, spec.record.moonLabel, spec.record.risingLabel]
        let values = [spec.record.sun, spec.record.moon, spec.record.rising]
        for i in 0..<3 {
            // Use the same measured text routine in a translated third-width canvas.
            context.saveGState(); context.translateBy(x: w * (CGFloat(i) - 1) / 3, y: 0)
            try text(labels[i], y: h * 0.695, size: h * 0.013, font: fonts.serif, color: subtle, tracking: 0.3, maxWidth: w / 3 * 0.92)
            try text(values[i], y: h * 0.731, size: h * 0.0215, font: fonts.serif, color: ink, maxWidth: w / 3 * 0.92)
            context.restoreGState()
        }
        if let note = spec.record.note {
            // The full disclosure is embedded in the paid artifact, not only the app.
            let face = CTFontCreateCopyWithAttributes(fonts.sans, h * 0.008, nil, nil)
            let attributed = NSAttributedString(string: note, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): face, NSAttributedString.Key(kCTForegroundColorAttributeName as String): subtle])
            let frame = CTFramesetterCreateFrame(CTFramesetterCreateWithAttributedString(attributed), CFRange(location: 0, length: 0), CGPath(rect: CGRect(x: w * 0.1, y: 0, width: w * 0.8, height: h * 0.046), transform: nil), nil)
            guard CTFrameGetVisibleStringRange(frame).length == attributed.length else { throw Failure.cannotFitText }
            context.saveGState(); context.translateBy(x: 0, y: h * 0.785); context.scaleBy(x: 1, y: -1)
            context.textMatrix = .identity; CTFrameDraw(frame, context); context.restoreGState()
        }
        rule(y: h * 0.788, from: w * 0.3, to: w * 0.7, width: h * 0.0008)
        try text("BORN", y: h * 0.822, size: h * 0.013, font: fonts.serif, color: subtle, tracking: 0.3)
        try text(spec.record.born, y: h * 0.852, size: h * 0.018, font: fonts.serif, color: ink)
        if !spec.record.place.isEmpty { try text(spec.record.place, y: h * 0.879, size: h * 0.016, font: fonts.serif, color: subtle, maxWidth: w * 0.78) }
        if let coords = spec.record.coordinates { try text(coords, y: h * 0.903, size: h * 0.0125, font: fonts.serif, color: subtle, tracking: 0.1) }
        try text("ORBITARA", y: h * 0.957, size: h * 0.0125, font: fonts.mark, color: accent, tracking: 0.52)
        if let logo {
            let width = h * 0.023, height = width * CGFloat(logo.height) / CGFloat(logo.width)
            context.saveGState(); context.translateBy(x: w / 2 - width / 2, y: h * 0.93); context.scaleBy(x: 1, y: -1)
            context.clip(to: CGRect(x: 0, y: 0, width: width, height: height), mask: logo)
            context.setFillColor(accent); context.fill(CGRect(x: 0, y: 0, width: width, height: height)); context.restoreGState()
        }
    }
}
