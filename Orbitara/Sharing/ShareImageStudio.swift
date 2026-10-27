import SwiftUI
import UIKit

/// Preview/Files/Photos/share all use the very same selected PNG, never hidden source text.
struct ShareImageStudio: View {
    let input: ShareCardInput
    @Environment(AppRouter.self) private var router
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var model: ShareImageModel
    @State private var caption: String
    @State private var hostTab: MainTabView.Destination?
    @State private var delivery: StudioDelivery?
    @State private var staged: [URL] = []
    @State private var saving = false
    @State private var localMessage: String?

    init(input: ShareCardInput) {
        self.input = input
        var options = ShareImageOptions(); options.night = Appearance.shared.isDark; options.words = ShareImageGateway.initialWords(input)
        _model = State(initialValue: ShareImageModel(owner: AuthService.shared.accountKey, options: options,
            account: { AuthService.shared.accountKey }, render: { try await ShareImageGateway.render(input, options: $0) }))
        _caption = State(initialValue: input.defaultCaption)
    }
    private var active: Bool { model.isCurrent && router.tab == hostTab && scenePhase == .active }
    private var editable: Bool { input.kind == .reading || input.kind == .journal }
    private var namesAllowed: Bool { ![.day, .journal].contains(input.kind) && !input.name.isEmpty }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text(input.studioSubtitle).textStyle(.todayBody).foregroundStyle(.inkSecondary)
                if model.isCurrent, let bytes = model.image, let image = UIImage(data: bytes) {
                    Image(uiImage: image).resizable().scaledToFit().frame(maxWidth: 320).frame(maxWidth: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 10)).accessibilityLabel("The image that will be shared")
                } else if model.working { ProgressView("Drawing your card…").frame(maxWidth: .infinity, minHeight: 200) }
                Picker("Format", selection: option(\.post)) { Text("Story · 9:16").tag(false); Text("Post · 4:5").tag(true) }.pickerStyle(.segmented)
                Toggle("Night", isOn: option(\.night))
                if namesAllowed { Toggle("Include names", isOn: option(\.includeNames)) }
                if editable {
                    if input.kind == .reading {
                        HStack {
                            Button("The highlight") { update { $0.words = ShareImageGateway.initialWords(input) } }
                            Spacer()
                            Button("All of it") { update { $0.words = ShareImageGateway.editLimit(input.body, journal: false) } }
                        }.frame(minHeight: 44)
                    }
                    Eyebrow(input.kind == .journal ? "Choose your words" : "Words on your card")
                    TextField("Words on your card", text: Binding(get: { model.options.words }, set: { value in
                        update { $0.words = ShareImageGateway.editLimit(value, journal: input.kind == .journal) }
                    }), axis: .vertical).lineLimit(4...8).textStyle(.todayBody)
                    if input.kind == .journal {
                        Text("\(model.options.words.unicodeScalars.count) / 280 characters\nYour original entry stays as you wrote it").textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                        Toggle("Include the date", isOn: option(\.showDate))
                        Text("Only the words in this preview go on your card.").textStyle(.todayCaption).foregroundStyle(.inkMuted)
                    } else { Text("Take out anything private before you share. Long readings may be shortened to fit; only the visible text goes on the card.").textStyle(.todayCaption).foregroundStyle(.inkMuted) }
                }
                Eyebrow("Your message")
                TextField("Caption", text: $caption, axis: .vertical).lineLimit(2...5).textStyle(.todayBody)
                    .onChange(of: caption) { if caption.count > 1000 { caption = String(caption.prefix(1000)) } }
                if let message = model.message ?? localMessage { Text(message).textStyle(.todayCaption).foregroundStyle(.inkSecondary).accessibilityAddTraits(.updatesFrequently) }
                PrimaryPill("Share image", action: share).disabled(!active || model.image == nil || saving || model.working)
                HStack {
                    Button("Save to Files", action: files)
                    Spacer()
                    Button(saving ? "Saving…" : "Save to Photos", action: photos)
                }.frame(minHeight: 44).disabled(!active || model.image == nil || saving || model.working)
                Button("Draw it again") { Task { await model.refresh() } }.frame(minHeight: 44).disabled(!active || model.working || saving)
            }.padding(24).frame(maxWidth: 640).frame(maxWidth: .infinity)
        }.background(Color.canvas.ignoresSafeArea()).foregroundStyle(.ink).tint(.gold)
        .navigationTitle(input.studioTitle).navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { close() } } }
        .onAppear { hostTab = router.tab }
        .task(id: model.options) {
            do { try await Task.sleep(for: .milliseconds(120)) } catch { return }
            guard model.isCurrent else { return }; await model.refresh()
        }
        .onChange(of: model.options) { delivery = nil; localMessage = nil; removeStaged() }
        .onChange(of: input) { close() }
        .onChange(of: AuthService.shared.accountKey) { close() }
        .onChange(of: router.tab) { if router.tab != hostTab { close() } }
        .onDisappear { model.cancel(); removeStaged() }
        .sheet(item: $delivery, onDismiss: removeStaged) { item in
            StudioDeliveryController(delivery: item, stillValid: { active && model.image != nil },
                openedShare: { if active { InvitationStore.shared.shareComposerOpened() } },
                finished: { saved in delivery = nil; if saved, active { localMessage = "A copy was saved to Files." }; removeStaged() })
        }
    }
    private func option(_ path: WritableKeyPath<ShareImageOptions, Bool>) -> Binding<Bool> {
        Binding(get: { model.options[keyPath: path] }, set: { value in update { $0[keyPath: path] = value } })
    }
    private func update(_ change: (inout ShareImageOptions) -> Void) { guard !saving else { return }; var options = model.options; change(&options); model.select(options) }
    private func share() {
        guard active, delivery == nil, let bytes = model.image else { return }
        let message = caption.isEmpty ? "https://myorbitara.app" : "\(caption)\n\nhttps://myorbitara.app"
        do { delivery = StudioDelivery(destination: .share([try stage(bytes), message])) }
        catch { localMessage = "Couldn't prepare the image for sharing. Please try again." }
    }
    private func files() {
        guard active, delivery == nil, let bytes = model.image else { return }
        do { delivery = StudioDelivery(destination: .files(try stage(bytes))) }
        catch { localMessage = "Couldn't prepare the image for Files. Please try again." }
    }
    private func stage(_ bytes: Data) throws -> URL {
        guard active, let folder = ReportArchive.exportFolder(uid: model.owner) else { throw ShareCardRenderer.Failure.invalid }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("Orbitara-\(input.kind.rawValue.lowercased())-\(UUID()).png")
        try bytes.write(to: url, options: [.atomic, .completeFileProtection]); staged.append(url)
        return url
    }
    private func photos() {
        guard active, let bytes = model.image, !saving else { return }
        saving = true
        Task {
            defer { saving = false }
            do {
                try await StudioPhotoSave.save(bytes) { active && model.image == bytes }
                if active { localMessage = "Image saved to Photos." }
            } catch StudioPhotoSave.Failure.denied { if active { localMessage = "Allow photo additions in Settings, or save the image to Files." } }
            catch { if active { localMessage = "Couldn't save the image. Please try again." } }
        }
    }
    private func removeStaged() { staged.forEach { try? FileManager.default.removeItem(at: $0) }; staged = [] }
    private func close() { delivery = nil; model.cancel(); removeStaged(); dismiss() }
}

extension ShareCardInput {
    var studioTitle: String { switch kind { case .streak: "Look how far you've come"; case .reading: "Did this sound like you?"; case .day: "Today's card"; case .synastry: "This is so us"; case .tarot: "A card worth keeping"; case .journal: "A little of you, shared" } }
    var studioSubtitle: String { switch kind { case .streak: "Small rituals feel even better together."; case .reading: "Your reading"; case .day: "For your story"; case .synastry: "Send it to your partner. Ask what they think."; case .tarot: "Send a little perspective to someone you love."; case .journal: "Your journal, your choice" } }
    var defaultCaption: String { switch kind {
    case .streak: "\(current) days of showing up for myself. Join me?"
    case .reading: "This one is so me. What does yours say? Ask your chart on Orbitara."
    case .day: "My day, by the stars. What does yours say? Read yours on Orbitara."
    case .synastry: "I explored our chart patterns on Orbitara. See what draws us together and how we handle our differences."
    case .tarot: "My card today. What does it bring to mind for you?"
    case .journal: "A little moment from my journal."
    } }
}
