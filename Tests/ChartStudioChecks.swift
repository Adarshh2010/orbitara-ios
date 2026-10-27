import CoreGraphics
import CoreText
import Foundation
import ImageIO
import PDFKit

@main enum ChartStudioChecks {
    static func normalize(_ value: String) -> String {
        // PDFKit may insert a line break immediately after an authored hyphen.
        value.replacingOccurrences(of: "-\\s+", with: "-", options: .regularExpression)
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
    static func main() throws {
        let fixtures = URL(fileURLWithPath: CommandLine.arguments[1])
        let output = URL(fileURLWithPath: CommandLine.arguments[2])
        let fontsDirectory = URL(fileURLWithPath: CommandLine.arguments[3])
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        func decode<T: Decodable>(_ name: String, _ type: T.Type) throws -> T {
            try JSONDecoder().decode(type, from: Data(contentsOf: fixtures.appendingPathComponent(name)))
        }
        let chart = try decode("chart.json", ChartSnapshot.self)
        let record = try decode("record.json", ChartBirthRecord.self)
        let catalog = try decode("catalog.json", StudioCatalog.self)
        let document = try decode("studio-report.json", ReportDocument.self)
        for name in ["newsreader_variable.ttf", "cormorantgaramond_regular.ttf", "dmsans_regular.ttf", "cinzel_regular.ttf"] {
            CTFontManagerRegisterFontsForURL(fontsDirectory.appendingPathComponent(name) as CFURL, .process, nil)
        }
        func font(_ name: String, _ size: CGFloat = 1) -> CTFont { CTFontCreateWithName(name as CFString, size, nil) }
        let fonts = ChartPosterWriter.Fonts(serif: font("CormorantGaramond-Light"), sans: font("DMSans-9ptRegular"), mark: font("Cinzel-Regular"))
        func style(_ stock: StudioCatalog.Stock) -> ReportPDFWriter.Style {
            .init(title: font("CormorantGaramond-Light", 40), heading: font("CormorantGaramond-Light", 27),
                body: font("Newsreader16pt-Regular", 12), italic: font("Newsreader16pt-Regular", 12), caption: font("DMSans-9ptRegular", 9),
                ink: ArtifactColor.make(stock.ink), muted: ArtifactColor.make(stock.subtle), gold: ArtifactColor.make(stock.accent), paper: ArtifactColor.make(stock.paper))
        }
        func rasterize(_ page: PDFPage, to url: URL) {
            let thumbnail = page.thumbnail(of: CGSize(width: 500, height: 750), for: .mediaBox)
            let source = CGImageSourceCreateWithData(thumbnail.tiffRepresentation! as CFData, nil)!
            let png = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)!
            CGImageDestinationAddImage(png, CGImageSourceCreateImageAtIndex(source, 0, nil)!, nil)
            precondition(CGImageDestinationFinalize(png))
        }
        precondition(catalog.sizes.count == 3 && catalog.stocks.count == 2 && document.isComplete)
        for page in catalog.sizes { for stock in catalog.stocks {
            let spec = ChartPosterSpec(chart: chart, record: record, page: page, stock: stock)
            let style = ReportPDFWriter.Style(title: font("CormorantGaramond-Light", 40), heading: font("CormorantGaramond-Light", 27),
                body: font("Newsreader16pt-Regular", 12), italic: font("Newsreader16pt-Regular", 12), caption: font("DMSans-9ptRegular", 9),
                ink: ArtifactColor.make(stock.ink), muted: ArtifactColor.make(stock.subtle), gold: ArtifactColor.make(stock.accent), paper: ArtifactColor.make(stock.paper))
            let destination = output.appendingPathComponent("\(page.id)-\(stock.id).pdf")
            let count = try ChartPosterWriter.write(spec, document: document, to: destination, fonts: fonts, reportStyle: style, logo: nil)
            let pdf = PDFDocument(url: destination)!
            precondition(count == pdf.pageCount && count > 12)
            let first = pdf.page(at: 0)!
            precondition(first.bounds(for: .mediaBox).size == page.bounds.size, "The cover must have true physical dimensions")
            precondition(abs(pdf.page(at: 1)!.bounds(for: .mediaBox).width - 595.28) < 0.1, "The reading remains A4 after the poster")
            let coverText = normalize(first.string ?? "")
            for words in [record.name, record.born, record.place, record.coordinates!, "THE NATAL CHART", "ORBITARA", record.sun, record.moon, record.rising] {
                precondition(coverText.contains(normalize(words)), "Missing cover text: \(words)")
            }
            let all = normalize(pdf.string ?? "")
            for section in document.sections {
                precondition(all.contains(normalize(section.title)), "Missing section \(section.id)")
                for block in section.blocks { precondition(all.contains(normalize(block.plainText)), "Lost text in \(section.id)") }
            }
            // A poster must contain drawing/text operators, not one full-page screenshot.
            let cg = CGPDFDocument(destination as CFURL)!, dictionary = cg.page(at: 1)!.dictionary!
            var resources: CGPDFDictionaryRef?
            precondition(CGPDFDictionaryGetDictionary(dictionary, "Resources", &resources))
            var xobjects: CGPDFDictionaryRef?
            if CGPDFDictionaryGetDictionary(resources!, "XObject", &xobjects) {
                precondition(CGPDFDictionaryGetCount(xobjects!) == 0, "The logo-free chart cover should be vector-only")
            }
            var pdfFonts: CGPDFDictionaryRef?
            precondition(CGPDFDictionaryGetDictionary(resources!, "Font", &pdfFonts) && CGPDFDictionaryGetCount(pdfFonts!) > 0)
            let fileSize = try Data(contentsOf: destination).count
            precondition(fileSize < 2_000_000)
            let thumbnail = first.thumbnail(of: CGSize(width: 500, height: 750), for: .mediaBox)
            let data = thumbnail.tiffRepresentation!
            let source = CGImageSourceCreateWithData(data as CFData, nil)!
            let pngURL = output.appendingPathComponent("\(page.id)-\(stock.id).png")
            let png = CGImageDestinationCreateWithURL(pngURL as CFURL, "public.png" as CFString, 1, nil)!
            CGImageDestinationAddImage(png, CGImageSourceCreateImageAtIndex(source, 0, nil)!, nil)
            precondition(CGImageDestinationFinalize(png))
        } }
        let referenceChart = try decode("reference-chart.json", ChartSnapshot.self)
        let referenceRecord = try decode("reference-record.json", ChartBirthRecord.self)
        let referenceReport = try decode("reference-report.json", ReportDocument.self)
        let referenceURL = output.appendingPathComponent("Reference.pdf")
        let referenceSpec = ChartPosterSpec(chart: referenceChart, record: referenceRecord, page: catalog.sizes[1], stock: catalog.stocks[0])
        _ = try ChartPosterWriter.write(referenceSpec, document: referenceReport, to: referenceURL, fonts: fonts, reportStyle: style(catalog.stocks[0]), logo: nil)
        let referencePDF = PDFDocument(url: referenceURL)!
        let referenceText = normalize(referencePDF.page(at: 0)!.string ?? "")
        precondition(referenceText.contains(normalize(referenceRecord.note!)))
        precondition(referenceText.contains(normalize(referenceRecord.moon)) && referenceText.contains("Unknown"))
        precondition(referenceText.contains("MOON AT NOON") && referenceText.contains("SUN AT NOON"))
        precondition(!referenceText.contains("0.00° N") && !referenceText.contains("AC"))
        rasterize(referencePDF.page(at: 0)!, to: output.appendingPathComponent("Reference.png"))
        rasterize(referencePDF.page(at: 3)!, to: output.appendingPathComponent("Reading-page.png"))

        let logoURL = fontsDirectory.deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Assets.xcassets/OrbitaraLogo.imageset/orbitara_logo_white.png")
        let logo = CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithURL(logoURL as CFURL, nil)!, 0, nil)!
        let branded = output.appendingPathComponent("Medium-Midnight.pdf")
        _ = try ChartPosterWriter.write(.init(chart: chart, record: record, page: catalog.sizes[1], stock: catalog.stocks[1]), document: document,
            to: branded, fonts: fonts, reportStyle: style(catalog.stocks[1]), logo: logo)
        let brandedPDF = PDFDocument(url: branded)!
        precondition(normalize(brandedPDF.page(at: 0)!.string ?? "").contains(record.name))
        rasterize(brandedPDF.page(at: 0)!, to: output.appendingPathComponent("Medium-Midnight.png"))
        do {
            _ = try ChartPosterWriter.write(.init(chart: chart, record: record, page: catalog.sizes[0], stock: catalog.stocks[0]), document: document.preview,
                to: output.appendingPathComponent("locked.pdf"), fonts: fonts,
                reportStyle: .init(title: fonts.serif, heading: fonts.serif, body: fonts.serif, italic: fonts.serif, caption: fonts.sans,
                    ink: ArtifactColor.make("#000000"), muted: ArtifactColor.make("#000000"), gold: ArtifactColor.make("#000000"), paper: ArtifactColor.make("#FFFFFF")), logo: nil)
            preconditionFailure("An incomplete/locked reading must not export as the full keepsake")
        } catch ReportPDFWriter.Failure.incomplete { }
        print("Chart PDF checks passed: six paper/size combinations, exact cover/A4 dimensions, selectable text, every report block, vector-only wheel/text, bounded size, incomplete-document rejection, reference disclosures and the approved logo. Rendered proofs: \(output.path)")
    }
}
