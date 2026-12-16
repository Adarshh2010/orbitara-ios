import CoreGraphics
import CoreText
import Foundation

/// Native Core Text pagination. Each page advances by its measured UTF-16 range, so long
/// writing continues onto more pages instead of being clipped to a fixed report length.
nonisolated enum ReportPDFWriter {
    struct Style: @unchecked Sendable {
        let title: CTFont
        let heading: CTFont
        let body: CTFont
        let italic: CTFont
        let caption: CTFont
        let ink: CGColor
        let muted: CGColor
        let gold: CGColor
        let paper: CGColor
    }
    enum Failure: Error { case incomplete, cannotCreate, cannotFitText }

    @discardableResult
    static func write(_ document: ReportDocument, to url: URL, style: Style, cover: ((CGContext) throws -> Void)? = nil) throws -> Int {
        guard document.isComplete else { throw Failure.incomplete }
        var bounds = CGRect(x: 0, y: 0, width: 595.28, height: 841.89)
        guard let consumer = CGDataConsumer(url: url as CFURL),
              let context = CGContext(consumer: consumer, mediaBox: &bounds, nil) else { throw Failure.cannotCreate }
        defer { context.closePDF() }
        let frameRect = CGRect(x: 52, y: 66, width: bounds.width - 104, height: bounds.height - 132)
        var page = 0
        if let cover { try cover(context); page = 1 }

        func attributes(_ font: CTFont, _ color: CGColor) -> [NSAttributedString.Key: Any] {
            var spacing: CGFloat = 10
            var leading: CGFloat = 4
            let paragraph = withUnsafePointer(to: &spacing) { spacingPtr in
                withUnsafePointer(to: &leading) { leadingPtr in
                    let settings = [
                        CTParagraphStyleSetting(spec: .paragraphSpacing, valueSize: MemoryLayout<CGFloat>.size, value: spacingPtr),
                        CTParagraphStyleSetting(spec: .lineSpacingAdjustment, valueSize: MemoryLayout<CGFloat>.size, value: leadingPtr)
                    ]
                    return CTParagraphStyleCreate(settings, settings.count)
                }
            }
            return [NSAttributedString.Key(kCTFontAttributeName as String): font,
                    // Variable-font ligature glyphs can be misread by Apple's PDF text extractor.
                    NSAttributedString.Key(kCTLigatureAttributeName as String): 0,
                    NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
                    NSAttributedString.Key(kCTParagraphStyleAttributeName as String): paragraph]
        }
        func add(_ text: String, to result: NSMutableAttributedString, font: CTFont, color: CGColor) {
            guard !text.isEmpty else { return }
            result.append(NSAttributedString(string: text + "\n", attributes: attributes(font, color)))
        }
        func furniture() {
            page += 1
            context.beginPDFPage(nil)
            context.setFillColor(style.paper)
            context.fill(bounds)
            context.setStrokeColor(style.gold)
            context.setLineWidth(0.5)
            context.move(to: CGPoint(x: 52, y: 46))
            context.addLine(to: CGPoint(x: bounds.width - 52, y: 46))
            context.strokePath()
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: "ORBITARA     " + document.reportKind.title.uppercased(), attributes: attributes(style.caption, style.muted)))
            context.textMatrix = .identity
            context.textPosition = CGPoint(x: 52, y: 30)
            CTLineDraw(line, context)
            let number = CTLineCreateWithAttributedString(NSAttributedString(string: String(page), attributes: attributes(style.caption, style.muted)))
            let width = CTLineGetTypographicBounds(number, nil, nil, nil)
            context.textPosition = CGPoint(x: bounds.width - 52 - width, y: 30)
            CTLineDraw(number, context)
        }
        func pages(_ text: NSAttributedString) throws {
            let framesetter = CTFramesetterCreateWithAttributedString(text)
            var offset = 0
            while offset < text.length {
                let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: offset, length: 0), CGPath(rect: frameRect, transform: nil), nil)
                let range = CTFrameGetVisibleStringRange(frame)
                guard range.length > 0 else { throw Failure.cannotFitText }
                furniture()
                context.textMatrix = .identity
                CTFrameDraw(frame, context)
                context.endPDFPage()
                offset += range.length
            }
        }

        let cover = NSMutableAttributedString(string: "")
        add(document.eyebrow.uppercased(), to: cover, font: style.caption, color: style.gold)
        add(document.title, to: cover, font: style.title, color: style.ink)
        if let subject = document.subject, subject != document.title { add(subject, to: cover, font: style.heading, color: style.ink) }
        add(document.subtitle, to: cover, font: style.heading, color: style.ink)
        add(document.dateLine, to: cover, font: style.body, color: style.muted)
        try pages(cover)
        for section in document.sections {
            let text = NSMutableAttributedString(string: "")
            if let eyebrow = section.eyebrow { add(eyebrow.uppercased(), to: text, font: style.caption, color: style.gold) }
            add(section.title, to: text, font: style.heading, color: style.ink)
            if let subtitle = section.subtitle { add(subtitle, to: text, font: style.caption, color: style.muted) }
            for block in section.blocks {
                add(block.plainText, to: text, font: block.italic == true ? style.italic : style.body, color: style.ink)
            }
            try pages(text)
        }
        let notes = NSMutableAttributedString(string: "")
        add("How this is made", to: notes, font: style.heading, color: style.ink)
        add(document.frameNote, to: notes, font: style.body, color: style.ink)
        document.provenance.forEach { add($0, to: notes, font: style.body, color: style.muted) }
        try pages(notes)
        return page
    }
}
