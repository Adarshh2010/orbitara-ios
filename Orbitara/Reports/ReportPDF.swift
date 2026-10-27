import CoreText
import SwiftUI
import UIKit

enum ReportPDF {
    enum Failure: Error { case accountChanged }

    static func export(_ document: ReportDocument, uid: String) throws -> URL {
        guard AuthService.shared.isSignedIn, uid == AuthService.shared.accountKey,
              let folder = ReportArchive.exportFolder(uid: uid) else { throw Failure.accountChanged }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("Orbitara-\(document.reportKind.rawValue)-\(UUID().uuidString).pdf")
        let day = UITraitCollection(userInterfaceStyle: .light)
        func color(_ token: Color) -> CGColor { UIColor(token).resolvedColor(with: day).cgColor }
        let style = ReportPDFWriter.Style(
            title: OrbitaraFont.uiFont(.serif, .regular, size: 40) as CTFont,
            heading: OrbitaraFont.uiFont(.serif, .regular, size: 27) as CTFont,
            body: OrbitaraFont.uiFont(.note, .regular, size: 12) as CTFont,
            italic: OrbitaraFont.uiFont(.note, .regular, size: 12, italic: true) as CTFont,
            caption: OrbitaraFont.uiFont(.sans, .medium, size: 9) as CTFont,
            ink: color(.ink), muted: color(.inkSecondary), gold: color(.gold), paper: color(.canvas))
        do {
            try ReportPDFWriter.write(document, to: url, style: style, cover: nil)
            try FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: url.path)
            return url
        } catch {
            try? FileManager.default.removeItem(at: url)
            throw error
        }
    }
}
