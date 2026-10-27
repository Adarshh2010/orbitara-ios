import QuickLook
import SwiftUI
import UIKit

struct ChartStudioView: View {
    let profile: UserProfile
    let mode: ChartStudioMode
    @Environment(AppRouter.self) private var router
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var gateway: ChartStudioGateway
    @State private var model: ChartArtifactModel
    @State private var data: StudioPreparedData?
    @State private var loading = true
    @State private var showsPurchase = false
    @State private var delivery: StudioDelivery?
    @State private var previewPDF: URL?
    @State private var localMessage: String?
    @State private var savingPhoto = false
    @State private var handingOff = false
    @State private var hostTab: MainTabView.Destination?
    @State private var staged: [URL] = []
    @State private var caption = "My Sun, Moon and Rising. Send me yours so we can compare."

    init(profile: UserProfile, mode: ChartStudioMode) {
        self.profile = profile; self.mode = mode
        let owner = AuthService.shared.accountKey
        let gateway = ChartStudioGateway(profile: profile, mode: mode, owner: owner)
        _gateway = State(initialValue: gateway)
        _model = State(initialValue: ChartArtifactModel(owner: owner, mode: mode, account: { AuthService.shared.accountKey },
            signedIn: { AuthService.shared.isSignedIn }, access: gateway.access, proof: gateway.proof,
            export: gateway.export, dispose: gateway.dispose, cancelWork: gateway.cancel))
    }
    private var active: Bool { model.isCurrent && hostTab == router.tab && scenePhase == .active }
    private var canAct: Bool { active && !loading && !model.working && !savingPhoto && !handingOff }
    private var title: String { mode == .poster ? "Chart studio" : mode == .wallpaper ? "Your big three, on your lock screen" : "Your sky, your signature" }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                if !model.isCurrent {
                    ContentUnavailableView("Your account changed", systemImage: "person.crop.circle", description: Text("Reopen the studio from your current profile."))
                } else {
                    Text(mode == .poster ? "Your chart, as a PDF" : mode == .wallpaper ? "Wallpaper" : "Let your friends meet your Sun, Moon and Rising.")
                        .textStyle(.ritual.size(28, lineHeight: 34))
                    if loading { ProgressView("Setting your chart") }
                    if let preview = model.preview, let image = UIImage(data: preview) {
                        Image(uiImage: image).resizable().scaledToFit()
                            .frame(maxWidth: 340).frame(maxWidth: .infinity)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                            .accessibilityLabel(mode == .poster ? "Poster preview" : "Image preview")
                    } else if !loading {
                        Text(mode == .natalCard && !model.hasAccess ? "Unlock your natal chart to preview and share your chart card." : "The preview isn't ready. Try again.")
                            .textStyle(.todayBody).foregroundStyle(.inkSecondary)
                    }
                    if let data {
                        if mode == .poster { printChoices(data.catalog) }
                        else { imageChoices }
                        if let note = data.record.note { Text(note).textStyle(.todayCaption).foregroundStyle(.inkSecondary) }
                        if mode == .poster { includes }
                    }
                    if model.working { ProgressView(mode == .poster ? "Preparing your PDF…" : "Preparing your image…") }
                    if let message = model.message { Text(message).textStyle(.todayBody).foregroundStyle(.inkSecondary).accessibilityAddTraits(.updatesFrequently) }
                    if let localMessage { Text(localMessage).textStyle(.todayBody).foregroundStyle(.inkSecondary).accessibilityAddTraits(.updatesFrequently) }
                    actions
                }
            }.padding(24).frame(maxWidth: 640).frame(maxWidth: .infinity)
        }
        .background(Color.canvas.ignoresSafeArea()).foregroundStyle(.ink).tint(.gold)
        .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
        .onAppear { hostTab = router.tab; if mode == .wallpaper { caption = "My big three." } }
        .task {
            let result = await gateway.load()
            guard !Task.isCancelled, model.isCurrent else { return }
            data = result; loading = false
            if result != nil { await model.checkAccess(); await model.refreshPreview() }
            else { localMessage = "Check your full birth date and details in Profile, then reopen the studio." }
        }
        .task(id: model.options) {
            guard data != nil, active else { return }
            await model.refreshPreview()
        }
        .onChange(of: model.options) { delivery = nil; previewPDF = nil; localMessage = nil; removeStaged() }
        .onChange(of: AuthService.shared.accountKey) { close() }
        .onChange(of: AuthService.shared.isSignedIn) { close() }
        .onChange(of: AccountState.shared.natalChartUnlocked) {
            if active, mode != .wallpaper { Task { await model.checkAccess() } }
        }
        .onChange(of: profile) { close() }
        .onChange(of: router.tab) { if hostTab != router.tab { close() } }
        .onChange(of: scenePhase) {
            if scenePhase == .active, data != nil, active {
                Task { await model.checkAccess(); await model.refreshPreview() }
            }
        }
        .onDisappear { model.cancel(); removeStaged() }
        .sheet(isPresented: $showsPurchase, onDismiss: { Task { await model.checkAccess(); await model.refreshPreview() } }) {
            OneTimePurchaseView(product: .natalChart) { }
        }
        .sheet(item: $delivery) { item in
            StudioDeliveryController(delivery: item, stillValid: { active && model.canUseArtifact },
                openedShare: { if active { InvitationStore.shared.shareComposerOpened() } },
                finished: { saved in
                    delivery = nil
                    if saved, active { localMessage = "A copy was saved to Files." }
                    removeStaged()
                })
        }
        .quickLookPreview($previewPDF)
    }

    private func printChoices(_ catalog: StudioCatalog) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Eyebrow("Paper")
            ForEach(catalog.stocks) { stock in
                Button {
                    var choice = model.options; choice.stock = stock.id; model.select(choice)
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(stock.label).textStyle(.todayBody.weight(.medium))
                            Text(stock.blurb).textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                        }
                        Spacer()
                        if model.options.stock == stock.id { Image(systemName: "checkmark").foregroundStyle(.gold) }
                    }.frame(minHeight: 48).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityAddTraits(model.options.stock == stock.id ? .isSelected : [])
            }
            Eyebrow("Page size").padding(.top, 8)
            Picker("Page size", selection: Binding(get: { model.options.page }, set: {
                var choice = model.options; choice.page = $0; model.select(choice)
            })) {
                ForEach(catalog.sizes) { page in Text("\(page.inches) · \(page.label)").tag(page.id) }
            }.pickerStyle(.menu)
            Text("Digital PDF. No physical print is shipped.").textStyle(.todayCaption).foregroundStyle(.inkMuted)
        }.disabled(model.working || savingPhoto || handingOff)
    }
    private var imageChoices: some View {
        VStack(alignment: .leading, spacing: 16) {
            if mode == .natalCard {
                Picker("Format", selection: Binding(get: { model.options.post }, set: {
                    var choice = model.options; choice.post = $0; model.select(choice)
                })) { Text("Story · 9:16").tag(false); Text("Post · 4:5").tag(true) }.pickerStyle(.segmented)
                Toggle("Include my name", isOn: Binding(get: { model.options.includeName }, set: {
                    var choice = model.options; choice.includeName = $0; model.select(choice)
                }))
                Text("Your birth date, time, place and coordinates aren't included in this card.")
                    .textStyle(.todayCaption).foregroundStyle(.inkMuted)
            }
            Toggle("Night", isOn: Binding(get: { model.options.night }, set: {
                var choice = model.options; choice.night = $0; model.select(choice)
            }))
            TextField("Caption", text: $caption, axis: .vertical).textStyle(.todayBody)
                .onChange(of: caption) { if caption.count > 2000 { caption = String(caption.prefix(2000)) } }
            if mode == .wallpaper {
                Text("Save the image, then choose it in your wallpaper settings. The top third stays clear for your clock.")
                    .textStyle(.todayCaption).foregroundStyle(.inkSecondary)
            }
        }.disabled(model.working || savingPhoto || handingOff)
    }
    private var includes: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(["Your chart as a poster, sharp at any print size", "A written reading of every planet: what it means and how it shows up in your real life", "Your strengths, growing edges, love, work and money, read from your own chart", "Your houses and the conversations between your planets", "Download it again any time"], id: \.self) {
                Text($0).textStyle(.todayBody).foregroundStyle(.inkSecondary)
            }
        }
    }
    @ViewBuilder private var actions: some View {
        if data != nil, model.isCurrent {
            if mode != .wallpaper, !model.hasAccess {
                if !AuthService.shared.isSignedIn {
                    Text("Log in from Profile to access or buy your natal chart.").textStyle(.todayBody)
                } else if model.accessState == .locked {
                    PrimaryPill("Buy natal report") { showsPurchase = true }.disabled(!canAct)
                    Text("One-time purchase. Pro doesn't include natal chart exports.").textStyle(.todayCaption).foregroundStyle(.inkMuted)
                }
                Button("Check purchase") { Task { await model.checkAccess(); await model.refreshPreview() } }.disabled(!canAct).frame(minHeight: 44)
            } else {
                PrimaryPill(mode == .poster ? "Download PDF" : "Share image") {
                    Task {
                        await model.prepareExport()
                        if mode != .poster, active { share() }
                    }
                }.disabled(!canAct)
            }
            if model.canUseArtifact, let artifact = model.artifact {
                switch artifact {
                case .pdf(let url):
                    Button("Open PDF") { if active { previewPDF = url } }.frame(minHeight: 44)
                    Button("Save to Files") { saveToFiles(.pdf(url)) }.frame(minHeight: 44)
                    Button("Share PDF", action: share).frame(minHeight: 44)
                case .png(let bytes):
                    Button("Save image to Files") { saveToFiles(.png(bytes)) }.frame(minHeight: 44)
                    Button(savingPhoto ? "Saving image…" : "Save image to Photos") { savePhoto(bytes) }.disabled(savingPhoto).frame(minHeight: 44)
                }
            }
            Button("Refresh preview") { Task { await model.refreshPreview() } }.disabled(!canAct).frame(minHeight: 44)
            if mode == .poster {
                NavigationLink("Read your written report") { PersonalReportView(profile: profile, kind: .natal) }
                    .frame(minHeight: 44)
            }
        }
    }
    private func share() {
        guard active, model.canUseArtifact, !handingOff, let artifact = model.artifact else { return }
        handingOff = true
        Task {
            defer { handingOff = false }
            let allowed = await model.checkAccess()
            guard allowed, active, model.canUseArtifact, model.artifact == artifact else { return }
            let items: [Any]
            switch artifact {
            case .pdf(let url): items = [url]
            case .png(let data): guard let image = UIImage(data: data) else { return }; items = caption.isEmpty ? [image] : [image, caption]
            }
            delivery = StudioDelivery(destination: .share(items))
        }
    }
    private func saveToFiles(_ artifact: ChartArtifact) {
        guard active, model.canUseArtifact, !handingOff else { return }
        handingOff = true
        Task {
            defer { handingOff = false }
            let allowed = await model.checkAccess()
            guard allowed, active, model.canUseArtifact, model.artifact == artifact else { return }
            if case .pdf(let url) = artifact { delivery = StudioDelivery(destination: .files(url)); return }
            guard case .png(let bytes) = artifact, let folder = ReportArchive.exportFolder(uid: model.owner) else { return }
            do {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                let url = folder.appendingPathComponent("Orbitara-\(mode.rawValue)-\(UUID()).png")
                try bytes.write(to: url, options: [.atomic, .completeFileProtection]); staged.append(url)
                delivery = StudioDelivery(destination: .files(url))
            } catch { localMessage = "Couldn't prepare your image for Files. Try again." }
        }
    }
    private func savePhoto(_ bytes: Data) {
        guard active, model.canUseArtifact, !savingPhoto else { return }
        savingPhoto = true
        Task {
            defer { savingPhoto = false }
            do {
                try await StudioPhotoSave.save(bytes) {
                    let allowed = await model.checkAccess()
                    return allowed && active && model.canUseArtifact && model.artifact == .png(bytes)
                }
                if active { localMessage = "Image saved to Photos." }
            } catch StudioPhotoSave.Failure.denied {
                if active { localMessage = "Allow photo additions in Settings to save this image. You can also save it to Files." }
            } catch { if active { localMessage = "Couldn't save the image. Please try again." } }
        }
    }
    private func removeStaged() { for url in staged { try? FileManager.default.removeItem(at: url) }; staged = [] }
    private func close() { delivery = nil; previewPDF = nil; showsPurchase = false; model.cancel(); removeStaged(); dismiss() }
}
