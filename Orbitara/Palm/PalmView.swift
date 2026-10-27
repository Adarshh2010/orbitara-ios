import AVFoundation
import PhotosUI
import SwiftUI
import UIKit

struct PalmView: View {
    let profile: UserProfile
    let onAsk: (String) -> Void
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var model = PalmModel()
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var importTask: Task<Void, Never>?
    @State private var importing = false
    @State private var camera = false
    @State private var cameraTask: Task<Void, Never>?
    @State private var cameraDenied = false
    @State private var confirmsSend = false
    @State private var confirmsReset = false
    @State private var showPro = false
    @State private var showQuestions = false
    @State private var selectedArea: PalmArea?
    @State private var showsLines = true

    private var isPro: Bool { AccountState.shared.isPremium }
    private var busy: Bool { model.isLoading || importing }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                if model.isForCurrentAccount {
                if let photo = model.photo { photoView(photo) }
                if importing { ProgressView("Preparing your photo…") }
                if model.isLoading {
                    ProgressView("Reading the visible lines in your photo…")
                    Text("This can take a moment. You can return to this reading later.").textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                } else if let reading = model.reading {
                    if reading.isValidPalm { resultView(reading) }
                    else {
                        Text("No palm found in this photo").textStyle(.heroHeadline)
                        Text("Hold your open hand steady in good light, fingers slightly apart, and let it fill the frame. Then take the photo again.")
                            .textStyle(.todayBody).foregroundStyle(.inkSecondary)
                    }
                } else if model.photo == nil {
                    captureGuide
                } else if model.session == nil {
                    Text("Ready to read this photo?").textStyle(.heroHeadline)
                    Text("Uses 1 question from your available allowance. Your photo and the profile details used for this reading are sent only when you confirm.")
                        .textStyle(.todayBody).foregroundStyle(.inkSecondary)
                    Text(AccountState.shared.questionsAvailable.map { "Questions available: \($0)" } ?? "Your allowance is checked by Orbitara when you send.")
                        .textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                    PrimaryPill("Read my palm") { confirmsSend = true }.disabled(busy)
                }
                if let notice = model.notice {
                    Text(notice.text).textStyle(.todayBody).foregroundStyle(.inkSecondary).accessibilityAddTraits(.updatesFrequently)
                    if notice.kind == .allowance {
                        Button("More questions") { showQuestions = true }.frame(minHeight: 44)
                    } else if notice.kind == .pro {
                        Button("Explore Orbitara Pro") { showPro = true }.frame(minHeight: 44)
                    }
                }
                if model.session != nil, model.reading == nil, !model.isLoading, model.notice?.kind != .rejected {
                    Button("Check this reading") { model.retry() }.frame(minHeight: 44).disabled(importing)
                    Button("Contact support") { if let url = URL(string: "mailto:support@myorbitara.app") { openURL(url) } }
                        .frame(minHeight: 44)
                }
                if model.photo != nil, !busy {
                    Button("Start over") { confirmsReset = true }.frame(minHeight: 44)
                }
                disclosure
                } else { ProgressView("Opening your palm reader…") }
            }.padding(24)
        }
        .background(Color.canvas).foregroundStyle(.ink).tint(.gold)
        .navigationTitle("Palm reading").navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $camera) {
            let uid = AuthService.shared.accountKey
            PalmCamera { data in
                guard uid == AuthService.shared.accountKey else { return }
                if let data { importPhoto(data) } else { model.showPhotoError("That photo couldn’t be read. Please capture again.") }
            }
        }
        .sheet(isPresented: $showPro) { PaywallView(reason: .palm) }
        .sheet(isPresented: $showQuestions) { QuestionStoreView() }
        .confirmationDialog("Send this photo for a palm reading?", isPresented: $confirmsSend, titleVisibility: .visible) {
            Button("Send photo · use 1 question") { model.begin(profile: profile) }
        } message: {
            Text("This sends the previewed photo, your name and the profile focus/details used for the reading to Orbitara’s reading service. It uses one available question.")
        }
        .confirmationDialog("Start a new palm reading?", isPresented: $confirmsReset, titleVisibility: .visible) {
            Button("Start over", role: .destructive) {
                model.startOver(); selectedPhoto = nil; selectedArea = nil; showsLines = true
            }
        } message: {
            Text(model.session != nil && model.reading == nil
                ? "The previous request may already have used a question. This removes its photo and request from this phone. A new reading uses a new question."
                : "This removes the photo and reading from this phone. A new reading uses a new question.")
        }
        .task(id: AuthService.shared.accountKey) { model.restore(); await AccountState.shared.refresh() }
        .onChange(of: selectedPhoto) { _, item in
            guard let item else { return }
            importTask?.cancel()
            let uid = AuthService.shared.accountKey
            importing = true
            importTask = Task {
                guard let data = try? await item.loadTransferable(type: Data.self), !Task.isCancelled,
                      uid == AuthService.shared.accountKey else {
                    if !Task.isCancelled, uid == AuthService.shared.accountKey {
                        importing = false
                        selectedPhoto = nil
                        model.showPhotoError("That photo couldn’t be downloaded. Please choose it again when you’re online.")
                    }
                    return
                }
                await prepare(data, owner: uid)
            }
        }
        .onChange(of: AuthService.shared.accountKey) {
            model.cancel()
            cameraTask?.cancel()
            importTask?.cancel(); importing = false; selectedPhoto = nil; selectedArea = nil
            camera = false; showPro = false; showQuestions = false; confirmsSend = false; confirmsReset = false
        }
        .onDisappear {
            model.cancel(); importTask?.cancel(); cameraTask?.cancel()
            camera = false; showPro = false; showQuestions = false; confirmsSend = false; confirmsReset = false
        }
        .onChange(of: scenePhase) { _, phase in if phase == .active { model.expireIfNeeded() } }
        .modifier(RemoteFeatureGate(key: "palmistry", title: "Palm reading"))
    }

    private var captureGuide: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Take a photo of your open palm. Orbitara reads your life, heart and head lines and the mounts, and writes up what palmistry traditionally sees in them.").textStyle(.todayBody)
            Eyebrow("For a clear reading")
            ForEach(["Use your dominant hand, palm facing the camera.", "Bright, even light. No flash.", "Fingers slightly apart, palm filling the frame."], id: \.self) { tip in
                Text(tip).textStyle(.todayCaption).foregroundStyle(.inkSecondary)
            }
            if cameraDenied {
                Text("Camera access is turned off for Orbitara. Turn it on in Settings to photograph your palm, or choose a photo you already have.").textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                Button("Open Settings") { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } }.frame(minHeight: 44)
            }
            PrimaryPill("Open camera") { openCamera() }.disabled(busy)
            PhotosPicker(selection: $selectedPhoto, matching: .images) { Label("Choose a photo", systemImage: "photo") }
                .frame(minHeight: 44).disabled(busy)
        }
    }

    private func photoView(_ photo: PalmPhoto) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if let image = UIImage(data: photo.jpeg) {
                Image(uiImage: image).resizable().aspectRatio(contentMode: .fit)
                    .overlay {
                        if showsLines, let reading = model.reading, reading.isValidPalm {
                            Canvas { context, size in
                                for trace in reading.traces where selectedArea == nil || selectedArea?.rawValue == trace.id {
                                    guard let area = PalmArea(rawValue: trace.id), trace.points.count >= 3 else { continue }
                                    let points = trace.points.compactMap { p -> CGPoint? in
                                        guard p.count == 2 else { return nil }
                                        return CGPoint(x: p[0] * size.width, y: p[1] * size.height)
                                    }
                                    var path = Path(); path.addLines(points)
                                    let dash: [CGFloat] = area == .head ? [7, 4] : area == .life ? [2, 4] : []
                                    context.stroke(path, with: .color(.black.opacity(0.65)), style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round, dash: dash))
                                    context.stroke(path, with: .color(area.color), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round, dash: dash))
                                }
                            }.accessibilityHidden(true)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 24))
                    .accessibilityLabel(model.reading?.traces.isEmpty == false && showsLines ? "Your palm photograph with approximate line annotations" : "Your palm photograph")
            }
            if let reading = model.reading, !reading.traces.isEmpty {
                Toggle("Show approximate lines", isOn: $showsLines).textStyle(.todayCaption)
                Text("Heart: solid · Head: dashed · Life: dotted").textStyle(.todayCaption).foregroundStyle(.inkSecondary)
            }
        }
    }

    @ViewBuilder private func resultView(_ reading: PalmReading) -> some View {
        Eyebrow("Your palm, traced")
        Text("A closer look at the lines that make your hand your own").textStyle(.heroHeadline)
        if !reading.metrics.isEmpty {
            TodayCard {
                VStack(alignment: .leading, spacing: 18) {
                    Eyebrow("Visible in this photo")
                    ForEach(PalmArea.allCases) { area in
                        if let metric = reading.metrics[area.rawValue] {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(area.trait).textStyle(.todayBody.weight(.semibold))
                                Text("Photo clarity: \(metric.clarity)%").textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                                if let strength = metric.strength {
                                    LabeledContent("Traditional expression", value: "\(strength)%").textStyle(.todayCaption)
                                } else { Text("No score available for this photo.").textStyle(.todayCaption).foregroundStyle(.inkSecondary) }
                            }.accessibilityElement(children: .combine)
                        }
                    }
                }
            }
        }
        Picker("Reading area", selection: $selectedArea) {
            Text("All lines").tag(Optional<PalmArea>.none)
            ForEach(PalmArea.allCases) { area in Text(area.title).tag(Optional(area)) }
        }.pickerStyle(.menu)
        ForEach(PalmArea.allCases.filter { selectedArea == nil || selectedArea == $0 }) { area in
            VStack(alignment: .leading, spacing: 12) {
                Text(area.title).textStyle(.heroHeadline).accessibilityAddTraits(.isHeader)
                Text(area.subtitle).textStyle(.todayCaption).foregroundStyle(.gold)
                if PalmReadingBridge.canRead(area, isPro: isPro) {
                    if let length = reading.metrics[area.rawValue]?.length { Text(length.capitalized).textStyle(.todayCaption).foregroundStyle(.inkSecondary) }
                    ForEach(Array(reading.text(for: area).components(separatedBy: "\n\n").enumerated()), id: \.offset) { _, paragraph in
                        Text(paragraph).textStyle(.todayReading).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                    }
                    Eyebrow("The tradition")
                    Text(area.lore).textStyle(.todayBody).foregroundStyle(.inkSecondary)
                } else {
                    Text("Part of Orbitara Pro").textStyle(.todayBody).foregroundStyle(.inkSecondary)
                    Button("Unlock \(area.title.lowercased())") { showPro = true }.frame(minHeight: 44)
                }
            }
            Hairline()
        }
        Button("Read it against my chart") { onAsk(askDraft(reading)) }.frame(minHeight: 44)
        ShareLink(item: shareText(reading)) { Label("Share reading", systemImage: "square.and.arrow.up") }.frame(minHeight: 44)
        Text("The reading begins with your photograph. Its language draws on the classical palmistry tradition described in Cheiro’s Palmistry for All.").textStyle(.todayCaption).foregroundStyle(.inkSecondary)
    }

    private var disclosure: some View {
        VStack(alignment: .leading, spacing: 10) {
            Hairline()
            Text("A traditional reading for reflection, based on the visible features of your photograph. Palm lines do not establish personality, health or lifespan.")
            Text("Your photo is sent to Orbitara’s reading service when you confirm. Your photo and reading expire on this phone after 24 hours. Start over or log out to remove them sooner.")
        }.textStyle(.todayCaption).foregroundStyle(.inkMuted)
    }

    private func shareText(_ reading: PalmReading) -> String {
        "My palm reading on Orbitara\n\n" + PalmArea.allCases.filter { PalmReadingBridge.canRead($0, isPro: isPro) }
            .map { $0.title + "\n" + reading.text(for: $0) }.joined(separator: "\n\n")
            + "\n\nA traditional reading for reflection. Palm lines do not establish personality, health or lifespan."
    }
    private func askDraft(_ reading: PalmReading) -> String {
        "Read these palm observations against my birth chart. How do they connect, and what should I reflect on next?\n\n"
            + PalmArea.allCases.filter { PalmReadingBridge.canRead($0, isPro: isPro) }.map { $0.title + ": " + String(reading.text(for: $0).prefix(1000)) }.joined(separator: "\n\n")
    }
    private func openCamera() {
        guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
            model.showPhotoError("This device has no camera. You can choose a photo of your palm instead."); return
        }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: cameraDenied = false; camera = true
        case .notDetermined:
            cameraTask?.cancel()
            let uid = AuthService.shared.accountKey
            cameraTask = Task {
                let granted = await AVCaptureDevice.requestAccess(for: .video)
                guard !Task.isCancelled, uid == AuthService.shared.accountKey else { return }
                cameraDenied = !granted
                if granted { camera = true }
            }
        default: cameraDenied = true
        }
    }
    private func importPhoto(_ data: Data) {
        importTask?.cancel()
        importing = true
        let uid = AuthService.shared.accountKey
        importTask = Task { await prepare(data, owner: uid) }
    }
    private func prepare(_ data: Data, owner: String) async {
        defer {
            if !Task.isCancelled, owner == AuthService.shared.accountKey { importing = false; selectedPhoto = nil }
        }
        do {
            let photo = try await Task.detached(priority: .userInitiated) { try PalmPhotoEncoder.prepare(data) }.value
            guard !Task.isCancelled, owner == AuthService.shared.accountKey else { return }
            model.usePhoto(photo)
        } catch {
            guard !Task.isCancelled, owner == AuthService.shared.accountKey else { return }
            model.showPhotoError(error.localizedDescription)
        }
    }
}

private extension PalmArea {
    var color: Color {
        switch self { case .heart: Color("AreaRose"); case .head: Color("AccentBlue"); case .life: Color("AreaOchre"); case .mounts: Color("AreaLavender") }
    }
}
