import CoreGraphics
import CoreText
import Foundation
import ImageIO

nonisolated enum ShareCardRenderer {
    struct Fonts: @unchecked Sendable { let display: CTFont; let sans: CTFont; let mark: CTFont }
    struct Sky: Decodable, Sendable { let s: [CGFloat]; let l: [CGFloat]; let p: [CGFloat] }
    struct Assets: @unchecked Sendable {
        let fonts: Fonts
        let charts: [String: Sky]
        let plates: [String: CGImage]
        let logo: CGImage?
        var moons: [CGImage] = []
        static func load(root: URL, names: [String], night: Bool, fonts: Fonts, logo: CGImage?, moonAngles: [Double] = []) -> Assets {
            func resource(_ name: String, folder: String) -> URL {
                let flat = root.appendingPathComponent(name)
                return FileManager.default.fileExists(atPath: flat.path) ? flat : root.appendingPathComponent(folder).appendingPathComponent(name)
            }
            let charts = (try? JSONDecoder().decode([String: Sky].self, from: Data(contentsOf: resource("sky_charts.json", folder: "Sky")))) ?? [:]
            var plates: [String: CGImage] = [:]
            for name in Set(names + ["orion"]) {
                let url = resource("engraving_\(name)\(night ? "" : "_ink").webp", folder: "Engravings")
                if let source = CGImageSourceCreateWithURL(url as CFURL, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil) { plates[name] = image }
            }
            let moons = moonAngles.compactMap { angle -> CGImage? in
                let frame = ((Int((angle / 5).rounded()) % 72) + 72) % 72
                let url = resource(String(format: "moon_%02d.webp", frame), folder: "Moon")
                return CGImageSourceCreateWithURL(url as CFURL, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) }
            }
            return Assets(fonts: fonts, charts: charts, plates: plates, logo: logo, moons: moons)
        }
    }
    struct PrintedText: Sendable { let words: String; let rect: CGRect }
    struct Result: Sendable { let png: Data; let text: [PrintedText] }
    enum Failure: Error { case invalid, cannotCreate, cannotFit(String) }

    static func render(_ spec: ShareCardSpec, night: Bool, post: Bool, assets: Assets) throws -> Result {
        guard let context = CGContext(data: nil, width: 1080, height: 1920, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { throw Failure.cannotCreate }
        context.translateBy(x: 0, y: 1920); context.scaleBy(x: 1, y: -1)
        let canvas = CardCanvas(context: context, spec: spec, night: night, assets: assets)
        try canvas.draw()
        guard let full = context.makeImage(), let selected = post ? full.cropping(to: CGRect(x: 0, y: 240, width: 1080, height: 1350)) : full else { throw Failure.cannotCreate }
        let bytes = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(bytes, "public.png" as CFString, 1, nil) else { throw Failure.cannotCreate }
        CGImageDestinationAddImage(destination, selected, nil)
        guard CGImageDestinationFinalize(destination) else { throw Failure.cannotCreate }
        return Result(png: bytes as Data, text: canvas.printed)
    }
}

nonisolated private final class CardCanvas {
    let c: CGContext, spec: ShareCardSpec, night: Bool, assets: ShareCardRenderer.Assets
    let paper: CGColor, ink: CGColor, muted: CGColor, accent: CGColor, faint: CGColor
    var printed: [ShareCardRenderer.PrintedText] = []
    init(context: CGContext, spec: ShareCardSpec, night: Bool, assets: ShareCardRenderer.Assets) {
        c = context; self.spec = spec; self.night = night; self.assets = assets
        paper = ArtifactColor.make(night ? "#09090D" : "#F8F5EE"); ink = ArtifactColor.make(night ? "#EDE3D0" : "#2A2018")
        muted = ArtifactColor.make(night ? "#9C958A" : "#7B6C5B")
        let accents = ["gold": ("#C8A96E", "#9C7A3C"), "love": ("#D9A08F", "#A4604F"), "ember": ("#E2A65C", "#B06F2C"), "journal": ("#C8A96E", "#9A7B38")]
        let pair = accents[spec.accent] ?? accents["gold"]!
        accent = ArtifactColor.make(night ? pair.0 : pair.1); faint = ink.copy(alpha: 0.18)!
    }
    func rule(_ y: CGFloat, _ x: CGFloat = 96, _ width: CGFloat = 888) {
        c.setStrokeColor(faint); c.setLineWidth(1.5); c.move(to: CGPoint(x: x, y: y)); c.addLine(to: CGPoint(x: x + width, y: y)); c.strokePath()
    }
    func sky(_ name: String, left: CGFloat, top: CGFloat, width: CGFloat, intensity: CGFloat) {
        guard let chart = assets.charts[name] else { return }
        func lines(_ data: [CGFloat], alpha: CGFloat, stroke: CGFloat) {
            c.setStrokeColor(ink.copy(alpha: alpha * intensity)!); c.setLineWidth(stroke); c.setLineCap(.round)
            for i in stride(from: 0, to: max(0, data.count - 3), by: 4) {
                c.move(to: CGPoint(x: left + data[i] * width, y: top + data[i + 1] * width))
                c.addLine(to: CGPoint(x: left + data[i + 2] * width, y: top + data[i + 3] * width))
            }; c.strokePath()
        }
        lines(chart.l, alpha: night ? 0.15 : 0.13, stroke: 1.8)
        if let image = assets.plates[name] {
            c.saveGState(); c.setAlpha((night ? 0.24 : 0.27) * intensity)
            let height = width * CGFloat(image.height) / CGFloat(image.width)
            c.translateBy(x: left, y: top + height); c.scaleBy(x: 1, y: -1)
            let rect = CGRect(x: 0, y: 0, width: width, height: height)
            c.clip(to: rect, mask: image); c.setFillColor(ink); c.fill(rect); c.restoreGState()
        }
        lines(chart.p, alpha: night ? 0.44 : 0.40, stroke: 2.8)
        for i in stride(from: 0, to: max(0, chart.s.count - 2), by: 3) {
            let magnitude = chart.s[i + 2], radius = max(0.55, (5.6 - magnitude) * 0.42) * 2.6
            c.setFillColor(ink.copy(alpha: (0.30 + 0.45 * min(1, max(0, (5.2 - magnitude) / 4))) * intensity)!)
            c.fillEllipse(in: CGRect(x: left + chart.s[i] * width - radius, y: top + chart.s[i + 1] * width - radius, width: radius * 2, height: radius * 2))
        }
    }
    func attributes(_ font: CTFont, size: CGFloat, color: CGColor, align: CTTextAlignment, spacing: CGFloat, tracking: CGFloat) -> [NSAttributedString.Key: Any] {
        var alignment = align, multiple = spacing
        let paragraph = withUnsafePointer(to: &alignment) { ap in withUnsafePointer(to: &multiple) { mp in
            var settings = [CTParagraphStyleSetting(spec: .alignment, valueSize: MemoryLayout<CTTextAlignment>.size, value: ap),
                CTParagraphStyleSetting(spec: .lineHeightMultiple, valueSize: MemoryLayout<CGFloat>.size, value: mp)]
            return CTParagraphStyleCreate(&settings, settings.count)
        } }
        return [NSAttributedString.Key(kCTFontAttributeName as String): CTFontCreateCopyWithAttributes(font, size, nil, nil),
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
            NSAttributedString.Key(kCTParagraphStyleAttributeName as String): paragraph,
            NSAttributedString.Key(kCTKernAttributeName as String): size * tracking]
    }
    @discardableResult func text(_ words: String, _ rect: CGRect, max: CGFloat, min: CGFloat? = nil, lines: Int = 20,
        sans: Bool = false, mark: Bool = false, color: CGColor? = nil, center: Bool = false, spacing: CGFloat = 1.08, tracking: CGFloat = 0,
        complete: Bool = false) throws -> CGFloat {
        guard !words.isEmpty else { return 0 }
        let font = mark ? assets.fonts.mark : sans ? assets.fonts.sans : assets.fonts.display
        var size = max, shown = words
        let lower = min ?? max
        func layout(_ value: String, size: CGFloat) -> (NSAttributedString, CTFrame, CGFloat, Bool) {
            let attributed = NSAttributedString(string: value, attributes: attributes(font, size: size, color: color ?? ink, align: center ? .center : .left, spacing: spacing, tracking: tracking))
            let setter = CTFramesetterCreateWithAttributedString(attributed)
            let frame = CTFramesetterCreateFrame(setter, CFRange(location: 0, length: 0), CGPath(rect: CGRect(origin: .zero, size: rect.size), transform: nil), nil)
            let height = ceil(CTFramesetterSuggestFrameSizeWithConstraints(setter, CFRange(location: 0, length: 0), nil, CGSize(width: rect.width, height: .greatestFiniteMagnitude), nil).height)
            return (attributed, frame, height, CTFrameGetVisibleStringRange(frame).length == attributed.length && height <= rect.height && CFArrayGetCount(CTFrameGetLines(frame)) <= lines)
        }
        var result = layout(shown, size: size)
        while !result.3 && size > lower { size = Swift.max(lower, size - 2); result = layout(shown, size: size) }
        if !result.3 {
            guard !complete else { throw ShareCardRenderer.Failure.cannotFit("Complete text: \(words.count) characters at \(size)pt; measured \(result.2), available \(rect.height), visible \(CTFrameGetVisibleStringRange(result.1).length)/\(result.0.length), lines \(CFArrayGetCount(CTFrameGetLines(result.1)))") }
            let characters = Array(words)
            var low = 0, high = characters.count
            while low < high {
                let middle = (low + high + 1) / 2
                if layout(String(characters.prefix(middle)) + "…", size: size).3 { low = middle } else { high = middle - 1 }
            }
            shown = String(characters.prefix(low)).trimmingCharacters(in: .whitespacesAndNewlines) + "…"
            result = layout(shown, size: size)
            guard result.3 else { throw ShareCardRenderer.Failure.cannotFit("Truncated layout: \(words.count) characters at \(size)pt, measured \(result.2), available \(rect.height)") }
        }
        c.saveGState(); c.translateBy(x: rect.minX, y: rect.maxY); c.scaleBy(x: 1, y: -1); c.textMatrix = .identity
        CTFrameDraw(result.1, c); c.restoreGState()
        printed.append(.init(words: shown, rect: CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: result.2)))
        return result.2
    }
    func draw() throws {
        c.setFillColor(paper); c.fill(CGRect(x: 0, y: 0, width: 1080, height: 1920))
        let short = spec.kind == .day || (spec.kind == .reading && spec.body.isEmpty)
        if spec.kind == .birthMoon || spec.kind == .twoMoons {
            // The Moon stands alone on the dark.
        } else if spec.kind == .synastry {
            sky(spec.plate, left: -43, top: 330, width: 626, intensity: 0.5)
            sky(spec.secondaryPlate, left: 497, top: 420, width: 626, intensity: 0.5)
        } else { sky(spec.plate, left: short ? 238 : 54, top: short ? 370 : 400, width: short ? 604 : 972, intensity: spec.kind == .streak ? 0.38 : short ? 1 : 0.45) }
        if spec.moonAngles == nil { sky("orion", left: -65, top: 1620, width: 562, intensity: 0.4) }
        if let logo = assets.logo {
            c.saveGState(); c.translateBy(x: 96, y: 311); c.scaleBy(x: 1, y: -1)
            let rect = CGRect(x: 0, y: 0, width: 40, height: 31)
            c.clip(to: rect, mask: logo); c.setFillColor(accent); c.fill(rect); c.restoreGState()
        }
        try text("ORBITARA", CGRect(x: 152, y: 274, width: 330, height: 46), max: 30, mark: true, color: accent, tracking: 0.34)
        try text(spec.label.uppercased(), CGRect(x: 600, y: 280, width: 384, height: 40), max: 22, min: 16, lines: 1, sans: true, color: muted, tracking: 0.12)
        rule(336)
        switch spec.kind {
        case .streak: try streak()
        case .reading: try reading()
        case .day: try day()
        case .journal: try journal()
        case .synastry: try synastry()
        case .tarot: try tarot()
        case .birthMoon: try birthMoon()
        case .twoMoons: try twoMoons()
        }
        rule(1490)
        try text(spec.footer, CGRect(x: 96, y: 1510, width: 590, height: 62), max: 36, min: 28, lines: 1)
        try text("myorbitara.app", CGRect(x: 730, y: 1518, width: 254, height: 40), max: 24, min: 19, lines: 1, sans: true, color: accent)
    }
    func moon(_ image: CGImage, cx: CGFloat, cy: CGFloat, r: CGFloat) {
        c.saveGState()
        c.addEllipse(in: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)); c.clip()
        c.translateBy(x: cx - r, y: cy + r); c.scaleBy(x: 1, y: -1)
        c.interpolationQuality = .high
        c.draw(image, in: CGRect(x: 0, y: 0, width: r * 2, height: r * 2)); c.restoreGState()
    }
    func birthMoon() throws {
        guard let image = assets.moons.first else { throw ShareCardRenderer.Failure.invalid }
        moon(image, cx: 540, cy: 765, r: 362)
        try text(spec.eyebrow.uppercased(), CGRect(x: 96, y: 1190, width: 888, height: 42), max: 23, min: 17, lines: 1, sans: true, color: accent, center: true, tracking: 0.12)
        try text(spec.headline, CGRect(x: 96, y: 1240, width: 888, height: 150), max: 110, min: 72, lines: 1, center: true)
        try text(spec.body, CGRect(x: 96, y: 1400, width: 888, height: 52), max: 34, min: 28, lines: 1, sans: true, color: muted, center: true)
    }
    func twoMoons() throws {
        guard assets.moons.count == 2, spec.provenance.count == 2 else { throw ShareCardRenderer.Failure.invalid }
        try text(spec.eyebrow.uppercased(), CGRect(x: 96, y: 480, width: 888, height: 42), max: 23, min: 17, lines: 1, sans: true, color: accent, center: true, tracking: 0.12)
        for (n, words) in [(spec.headline, spec.body), (spec.provenance[0], spec.provenance[1])].enumerated() {
            let left = 96 + CGFloat(n) * 444
            moon(assets.moons[n], cx: left + 222, cy: 800, r: 200)
            try text(words.0, CGRect(x: left + 12, y: 1050, width: 420, height: 90), max: 66, min: 40, lines: 1, center: true)
            try text(words.1, CGRect(x: left + 12, y: 1150, width: 420, height: 60), max: 34, min: 26, lines: 1, sans: true, color: muted, center: true)
        }
    }
    func streak() throws {
        let path = CGMutablePath(); path.move(to: CGPoint(x: 540, y: 440))
        path.addCurve(to: CGPoint(x: 540, y: 610), control1: CGPoint(x: 595, y: 498), control2: CGPoint(x: 587, y: 562))
        path.addCurve(to: CGPoint(x: 540, y: 440), control1: CGPoint(x: 493, y: 562), control2: CGPoint(x: 485, y: 498)); path.closeSubpath()
        c.saveGState(); c.addPath(path); c.clip()
        if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [ArtifactColor.make("#F6D58C"), ArtifactColor.make("#D4703A")] as CFArray, locations: [0, 1]) {
            c.drawLinearGradient(gradient, start: CGPoint(x: 540, y: 440), end: CGPoint(x: 540, y: 610), options: [])
        }; c.restoreGState()
        try text("\(spec.current)", CGRect(x: 96, y: 675, width: 888, height: 410), max: spec.current >= 1000 ? 300 : spec.current >= 100 ? 380 : 460, min: 240, lines: 1, center: true)
        try text(spec.headline, CGRect(x: 96, y: 1092, width: 888, height: 90), max: 66, center: true)
        try text(spec.body, CGRect(x: 96, y: 1320, width: 888, height: 50), max: 27, min: 20, lines: 1, sans: true, color: muted, center: true)
        if spec.longest > spec.current { try text("Personal best  ·  \(spec.longest) days", CGRect(x: 96, y: 1380, width: 888, height: 48), max: 27, sans: true, color: muted, center: true) }
    }
    func reading() throws {
        try text(spec.eyebrow.uppercased(), CGRect(x: 96, y: 410, width: 888, height: 42), max: 23, min: 17, lines: 1, sans: true, color: accent, tracking: 0.12)
        let receipt = spec.provenance
        let floor: CGFloat = receipt.isEmpty ? 1430 : 1360 - CGFloat(receipt.count) * 52
        let top: CGFloat = spec.body.isEmpty ? 1046 : 486
        let height = try text(spec.headline, CGRect(x: 96, y: top, width: 888, height: spec.body.isEmpty ? floor - top : (floor - top) * 0.58), max: 104, min: 58, lines: 9, spacing: 1.02)
        if !spec.body.isEmpty { try text(spec.body, CGRect(x: 96, y: top + height + 40, width: 888, height: Swift.max(40, floor - top - height - 40)), max: 32, min: 28, sans: true, color: muted, spacing: 1.42) }
        if !receipt.isEmpty {
            let y = 1420 - CGFloat(receipt.count) * 52
            try text("WHY THIS READING", CGRect(x: 96, y: y - 42, width: 888, height: 34), max: 23, sans: true, color: accent, tracking: 0.12)
            for (index, line) in receipt.enumerated() { try text("—  \(line)", CGRect(x: 96, y: y + CGFloat(index) * 52, width: 888, height: 44), max: 28, min: 22, lines: 1, sans: true) }
        }
    }
    func day() throws {
        try text(spec.eyebrow.uppercased(), CGRect(x: 96, y: 700, width: 888, height: 46), max: 23, sans: true, color: accent, center: true, tracking: 0.12)
        try text(spec.headline, CGRect(x: 96, y: 756, width: 888, height: 220), max: 84, min: 54, lines: 3, center: true)
        if let focus = spec.dayFocus, !focus.isEmpty {
            try text(focus, CGRect(x: 96, y: 992, width: 888, height: 40), max: 26, min: 22, lines: 1, sans: true, color: muted, center: true)
        }
        if let picks = spec.picks, !picks.isEmpty {
            rule(1048)
            for (index, pick) in picks.prefix(4).enumerated() {
                let y = 1060 + CGFloat(index) * 76
                try text(pick.label.uppercased(), CGRect(x: 96, y: y + 6, width: 210, height: 50), max: 23, min: 20, lines: 2, sans: true, color: accent, tracking: 0.08)
                try text(pick.value, CGRect(x: 336, y: y, width: 648, height: 68), max: 36, min: 26, lines: 2)
            }
        }
        if let why = spec.provenance.first {
            try text(why, CGRect(x: 96, y: 1380, width: 888, height: 110), max: 28, min: 22, lines: 3, sans: true, color: muted, center: true, spacing: 1.12)
        }
    }
    func journal() throws {
        try text("“", CGRect(x: 91, y: 570, width: 888, height: 160), max: 140, min: 96, color: accent)
        try text(spec.headline, CGRect(x: 96, y: 737, width: 888, height: 630), max: 100, min: 36, lines: 18, spacing: 1.13, complete: true)
        try text(spec.eyebrow.uppercased(), CGRect(x: 96, y: 1380, width: 888, height: 48), max: 23, min: 19, lines: 1, sans: true, color: muted, tracking: 0.12)
    }
    func synastry() throws {
        let radius: CGFloat = 150, cy: CGFloat = 640
        c.setLineWidth(2); c.setStrokeColor(accent.copy(alpha: 0.67)!)
        for cx in [462.0, 618.0] { c.strokeEllipse(in: CGRect(x: cx - radius, y: cy - radius, width: radius * 2, height: radius * 2)) }
        c.setStrokeColor(faint); c.strokeEllipse(in: CGRect(x: 276, y: 376, width: 528, height: 528))
        c.setStrokeColor(accent); c.setLineWidth(3); c.addArc(center: CGPoint(x: 540, y: cy), radius: 264, startAngle: -.pi / 2, endAngle: -.pi / 2 + 2 * .pi * CGFloat(spec.score ?? 0) / 100, clockwise: false); c.strokePath()
        try text("\(spec.score ?? 0)%", CGRect(x: 330, y: 563, width: 420, height: 160), max: 129, min: 96, lines: 1, center: true)
        try text(spec.headline, CGRect(x: 96, y: 930, width: 888, height: 100), max: 84, min: 48, lines: 1, center: true)
        try text(spec.eyebrow, CGRect(x: 96, y: 1040, width: 888, height: 48), max: 27, sans: true, color: muted, center: true)
        try text(spec.provenance.first ?? "", CGRect(x: 96, y: 1100, width: 888, height: 44), max: 23, min: 18, lines: 1, sans: true, color: accent, center: true)
        for (index, metric) in spec.metrics.enumerated() {
            let x = 96 + CGFloat(index) * 232
            try text(metric.label.uppercased(), CGRect(x: x, y: 1170, width: 192, height: 40), max: 19, min: 16, lines: 1, sans: true, color: muted)
            try text("\(metric.value)", CGRect(x: x, y: 1215, width: 192, height: 88), max: 60)
            c.setStrokeColor(faint); c.setLineWidth(2); c.move(to: CGPoint(x: x, y: 1310)); c.addLine(to: CGPoint(x: x + 184, y: 1310)); c.strokePath()
            c.setStrokeColor(accent); c.setLineWidth(3); c.move(to: CGPoint(x: x, y: 1310)); c.addLine(to: CGPoint(x: x + 184 * CGFloat(metric.value) / 100, y: 1310)); c.strokePath()
        }
        try text(spec.body, CGRect(x: 96, y: 1350, width: 888, height: 100), max: 42, min: 32, lines: 2, center: true)
    }
    func tarot() throws {
        let rect = CGRect(x: 330, y: 410, width: 420, height: 680)
        c.setFillColor(ArtifactColor.make(night ? "#121218" : "#F1EBDF")); c.addPath(CGPath(roundedRect: rect, cornerWidth: 22, cornerHeight: 22, transform: nil)); c.fillPath()
        c.setStrokeColor(accent); c.setLineWidth(2); c.addPath(CGPath(roundedRect: rect, cornerWidth: 22, cornerHeight: 22, transform: nil)); c.strokePath()
        c.setStrokeColor(accent.copy(alpha: 0.4)!); c.setLineWidth(1.4); c.stroke(rect.insetBy(dx: 20, dy: 20))
        try text(spec.numeral, CGRect(x: 350, y: 462, width: 380, height: 70), max: 50, color: accent, center: true)
        let center = CGPoint(x: 540, y: 710)
        c.setStrokeColor(accent.copy(alpha: 0.67)!); c.setLineWidth(1.6)
        for i in 0..<36 {
            let angle = CGFloat(i) * .pi / 18, end: CGFloat = i % 3 == 0 ? 148 : 124
            c.move(to: CGPoint(x: center.x + 100 * cos(angle), y: center.y + 100 * sin(angle)))
            c.addLine(to: CGPoint(x: center.x + end * cos(angle), y: center.y + end * sin(angle)))
        }; c.strokePath()
        for radius in [90.0, 64.0] { c.strokeEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)) }
        let star = CGMutablePath()
        for i in 0..<16 { let angle = CGFloat(i) * .pi / 8 - .pi / 2, r: CGFloat = i % 2 == 0 ? 50 : 16
            let point = CGPoint(x: center.x + r * cos(angle), y: center.y + r * sin(angle))
            if i == 0 { star.move(to: point) } else { star.addLine(to: point) }
        }; star.closeSubpath(); c.addPath(star); c.setFillColor(accent); c.fillPath()
        try text(spec.headline.uppercased(), CGRect(x: 370, y: 900, width: 340, height: 106), max: 40, min: 28, lines: 2, mark: true, center: true)
        try text(spec.arcana.uppercased(), CGRect(x: 350, y: 1018, width: 380, height: 40), max: 19, sans: true, color: muted, center: true, tracking: 0.12)
        let h = try text(spec.provenance.first ?? "", CGRect(x: 96, y: 1150, width: 888, height: 150), max: 66, min: 44, lines: 2, center: true)
        try text(spec.body, CGRect(x: 96, y: 1180 + h, width: 888, height: Swift.max(40, 270 - h)), max: 30, min: 26, lines: 4, sans: true, color: muted, center: true, spacing: 1.42)
    }
}
