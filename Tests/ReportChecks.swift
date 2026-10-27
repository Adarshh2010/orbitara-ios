import CoreGraphics
import CoreText
import Foundation
import PDFKit

@main
enum ReportChecks {
    static func main() throws {
        let args = CommandLine.arguments
        let fixture = URL(fileURLWithPath: args[1])
        let output = URL(fileURLWithPath: args[2])
        let decoded = try JSONDecoder().decode(ReportDocument.self, from: Data(contentsOf: fixture))
        precondition(decoded.isComplete)
        precondition(decoded.sections.count == 12)
        precondition(!decoded.preview.isComplete && decoded.preview.sections.map(\.id) == ["glance", "flows"])
        let fontDir = URL(fileURLWithPath: args[3])
        for name in ["newsreader_variable.ttf", "cormorantgaramond_regular.ttf", "dmsans_regular.ttf"] {
            CTFontManagerRegisterFontsForURL(fontDir.appendingPathComponent(name) as CFURL, .process, nil)
        }
        func font(_ name: String, _ size: CGFloat) -> CTFont { CTFontCreateWithName(name as CFString, size, nil) }
        let style = ReportPDFWriter.Style(title: font("CormorantGaramond-Light", 40), heading: font("CormorantGaramond-Light", 27),
            body: font("Newsreader16pt-Regular", 12), italic: font("Newsreader16pt-Regular", 12), caption: font("DMSans-9ptRegular", 9),
            ink: CGColor(gray: 0.15, alpha: 1), muted: CGColor(gray: 0.4, alpha: 1),
            gold: CGColor(red: 0.65, green: 0.5, blue: 0.25, alpha: 1), paper: CGColor(gray: 0.98, alpha: 1))
        let pages = try ReportPDFWriter.write(decoded, to: output, style: style)
        let pdf = PDFDocument(url: output)!
        precondition(pdf.pageCount == pages && pages >= 14)
        let actual = normalize(pdf.string ?? "")
        for section in decoded.sections {
            precondition(actual.contains(normalize(section.title)), section.id)
            for block in section.blocks {
                precondition(actual.contains(normalize(block.plainText)), "Missing text in \(section.id)")
            }
        }
        do {
            _ = try ReportPDFWriter.write(decoded.preview, to: output.deletingLastPathComponent().appendingPathComponent("locked.pdf"), style: style)
            preconditionFailure("A locked preview must never export as a full report")
        } catch ReportPDFWriter.Failure.incomplete { }

        // A very long chapter, including non-BMP text, must cross pages without losing its end.
        let long = (0..<900).map { "Sentence \($0): a long chapter keeps every word, including café and the Moon 🌙." }.joined(separator: "\n\n")
        let blocks = [ReportDocument.Block(kind: "paragraph", text: long, lead: true, italic: false, title: nil, items: nil, rows: nil)]
        var sections = decoded.sections
        sections[2] = ReportDocument.Section(id: "opening", title: "Long chapter", eyebrow: nil, subtitle: nil, blocks: blocks)
        let stress = ReportDocument(title: decoded.title, subtitle: decoded.subtitle, eyebrow: decoded.eyebrow, dateLine: decoded.dateLine,
            frameNote: decoded.frameNote, provenance: decoded.provenance, sections: sections)
        let stressURL = output.deletingLastPathComponent().appendingPathComponent("long-report.pdf")
        let longPages = try ReportPDFWriter.write(stress, to: stressURL, style: style)
        let extracted = normalize(PDFDocument(url: stressURL)?.string ?? "")
        for i in 0..<900 { precondition(extracted.contains("Sentence\(i):"), "Lost sentence \(i)") }
        precondition(longPages > pages + 5)
        for name in ["natal", "natal-exact", "year2027", "year2027-exact"] {
            let url = fixture.deletingLastPathComponent().appendingPathComponent(name + ".json")
            let document = try JSONDecoder().decode(ReportDocument.self, from: Data(contentsOf: url))
            precondition(document.isComplete && !document.preview.isComplete, name)
            let destination = output.deletingLastPathComponent().appendingPathComponent(name + ".pdf")
            let count = try ReportPDFWriter.write(document, to: destination, style: style)
            let written = PDFDocument(url: destination)!
            precondition(written.pageCount == count)
            let extracted = normalize(written.string ?? "")
            for section in document.sections {
                precondition(extracted.contains(normalize(section.title)), name + ":" + section.id)
                for block in section.blocks {
                    // Remove page furniture before looking for paragraphs that span pages.
                    let content = (written.string ?? "").replacingOccurrences(of: "ORBITARA[^\\n]*\\n?", with: "", options: .regularExpression)
                    precondition(normalize(content).contains(normalize(block.plainText)), name + ":" + section.id + ":" + block.plainText.prefix(60))
                }
            }
            if name == "year2027" { precondition(document.sections.count == 22) }
            if name == "natal" { precondition(!document.sections.contains { $0.id == "houses" || $0.id == "ascendant" || $0.id == "planet_moon" }) }
        }
        print("Report checks passed: compatibility, natal with/without time, all 22 year sections, preview boundary, every exported block and 900-sentence pagination (\(pages)/\(longPages) pages).")
    }

    private static func normalize(_ text: String) -> String { text.precomposedStringWithCompatibilityMapping.filter { !$0.isWhitespace } }
}
