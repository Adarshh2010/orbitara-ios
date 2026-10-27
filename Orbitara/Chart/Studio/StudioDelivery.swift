import Photos
import SwiftUI
import UIKit

struct StudioDelivery: Identifiable {
    enum Destination { case share([Any]), files(URL) }
    let id = UUID()
    let destination: Destination
}

struct StudioDeliveryController: UIViewControllerRepresentable {
    let delivery: StudioDelivery
    let stillValid: () -> Bool
    let openedShare: () -> Void
    let finished: (Bool) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(finished: finished) }
    func makeUIViewController(context: Context) -> UIViewController {
        guard stillValid() else { return UIViewController() }
        switch delivery.destination {
        case .share(let items):
            let controller = StudioActivityController(activityItems: items, applicationActivities: nil)
            controller.didOpen = openedShare
            controller.completionWithItemsHandler = { _, _, _, _ in Task { @MainActor in finished(false) } }
            return controller
        case .files(let url):
            let controller = UIDocumentPickerViewController(forExporting: [url], asCopy: true)
            controller.delegate = context.coordinator
            return controller
        }
    }
    func updateUIViewController(_ controller: UIViewController, context: Context) {}
    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let finished: (Bool) -> Void
        init(finished: @escaping (Bool) -> Void) { self.finished = finished }
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) { finished(!urls.isEmpty) }
        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) { finished(false) }
    }
}

private final class StudioActivityController: UIActivityViewController {
    var didOpen: (() -> Void)?
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        didOpen?(); didOpen = nil
    }
}

@MainActor enum StudioPhotoSave {
    enum Failure: Error { case denied, accountChanged }
    static func save(_ data: Data, stillValid: @escaping () async -> Bool) async throws {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else { throw Failure.denied }
        guard await stillValid(), !Task.isCancelled else { throw Failure.accountChanged }
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetCreationRequest.forAsset().addResource(with: .photo, data: data, options: nil)
        }
    }
}
