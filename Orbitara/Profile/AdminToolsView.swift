import CoreText
import QuickLook
import SwiftUI
import UIKit

/// Android's local QA tools, using native grouped forms. This is not the server Control Center.
struct AdminToolsView: View {
    let profile: UserProfile
    @Environment(\.dismiss) private var dismiss
    @State private var owner = AuthService.shared.accountKey
    @State private var values = AdminPreview()
    @State private var paywall: OneTimeProduct?
    @State private var showsPro = false
    @State private var showsQuestions = false
    @State private var showsWelcome = false
    @State private var buildingPDF = false
    @State private var refreshing = false
    @State private var confirmsCache = false
    @State private var previewURL: URL?
    @State private var staged: [URL] = []
    @State private var message: String?

    var body: some View {
        Group {
            if AdminAccess.allowed {
                Form {
                    Section {
                        Button("Preview unlocked features") {
                            values = AdminPreview(pro: true, natal: true, forecast: true, reports: 10, questions: 100, streak: 30)
                            apply()
                        }
                        Button("Preview a free account") { values = AdminPreview(); apply() }
                        Button("Stop local preview", role: .destructive) {
                            AdminPreviewStore.shared.reset(); readLive()
                            message = "Live account display restored."
                        }.disabled(!AdminPreviewStore.shared.isActive)
                    } header: { Text("Local presentation") } footer: {
                        Text("Preview values stay on this screen's account and reset at logout or app restart. Server quotas, receipts and stored balances stay live. Purchases are paused while preview is active.")
                    }
                    Section("Feature preview") {
                        Toggle("Orbitara Pro", isOn: $values.pro)
                        Toggle("Natal chart", isOn: $values.natal)
                        Toggle("Your 2027", isOn: $values.forecast)
                        Stepper("Compatibility reports: \(values.reports)", value: $values.reports, in: 0 ... 10_000)
                        Button("Add five report previews") { values.reports = min(values.reports + 5, 10_000); apply() }
                        Button("Reset report previews") { values.reports = 0; apply() }
                    }
                    Section {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Questions")
                            TextField("Question count", value: $values.questions, format: IntegerFormatStyle<Int>.number).keyboardType(.numberPad)
                        }
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Streak days")
                            TextField("Streak days", value: $values.streak, format: IntegerFormatStyle<Int>.number).keyboardType(.numberPad)
                        }
                        Button("Apply local preview", action: apply)
                    } header: {
                        Text("Questions and streak display")
                    } footer: {
                        Text("These change presentation only. Streak claims and paid-export verification still use the real account.")
                    }
                    Section("Paywalls and studios") {
                        Button("Orbitara Pro paywall") { showsPro = true }
                        ForEach(OneTimeProduct.allCases) { product in
                            Button(product.title + " purchase sheet") { paywall = product }
                        }
                        Button("Question packs") { showsQuestions = true }
                        Button("Pro welcome preview") { showsWelcome = true }
                        NavigationLink("Chart print studio") { ChartStudioView(profile: profile, mode: .poster) }
                        NavigationLink("2027 report and studio") { PersonalReportView(profile: profile, kind: .year2027) }
                        NavigationLink("Compatibility report and studio") { CompatibilityReportEntry(profile: profile) }
                        NavigationLink("Streak roadmap preview") { StreakView() }
                    }
                    Section {
                        Button("Build sample 2027 PDF") { generate(.year2027) }
                        Button("Build sample compatibility PDF") { generate(.compatibility) }
                        if buildingPDF { ProgressView("Building sample PDF…") }
                    } header: { Text("PDF engine checks") } footer: {
                        Text("Builds the complete authored report from sample birth details on this iPhone, then opens Quick Look. No report-writing request or purchase is made.")
                    }
                    .disabled(buildingPDF)
                    Section("Local cache tools") {
                        Button(refreshing ? "Reloading reading…" : "Reload today's published reading", action: reloadReading)
                            .disabled(refreshing)
                        Button("Clear local chart cache", role: .destructive) { confirmsCache = true }
                    }
                    Section("Access") {
                        Text("Internal builds allow QA access. Release builds require a verified account whose email hash is configured by the owner.")
                            .textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                        if let email = AuthService.shared.email {
                            Button("Copy this account's admin email hash") {
                                UIPasteboard.general.string = AdminAccess.hash(email: email)
                                message = "Admin email hash copied."
                            }
                        }
                    }
                    if let message { Section { Text(message).textStyle(.todayBody) } }
                }
                .listStyle(.insetGrouped).scrollContentBackground(.hidden)
            } else {
                ContentUnavailableView("Developer tools unavailable", systemImage: "lock")
            }
        }
        .background(Color.canvas.ignoresSafeArea()).tint(.gold)
        .navigationTitle("Developer tools").navigationBarTitleDisplayMode(.inline)
        .onAppear { values = AdminPreviewStore.shared.value ?? liveValues }
        .onChange(of: AuthService.shared.accountKey) { close() }
        .onChange(of: AdminAccess.allowed) { _, allowed in if !allowed { close() } }
        .sheet(isPresented: $showsPro) { PaywallView() }
        .sheet(isPresented: $showsQuestions) { QuestionStoreView() }
        .sheet(item: $paywall) { product in OneTimePurchaseView(product: product, onDelivered: {}) }
        .fullScreenCover(isPresented: $showsWelcome) { ProConfirmationView { showsWelcome = false } }
        .quickLookPreview($previewURL)
        .onChange(of: previewURL) { _, url in if url == nil { cleanup() } }
        .onDisappear { if previewURL == nil { cleanup() } }
        .confirmationDialog("Clear this account's local chart cache?", isPresented: $confirmsCache, titleVisibility: .visible) {
            Button("Clear cache", role: .destructive) {
                guard current else { return }
                ChartCacheBridge.shared.clear(owner: owner)
                message = "Cached charts will rebuild when opened."
            }
        }
    }
    private var current: Bool { AdminAccess.allowed && owner == AuthService.shared.accountKey }
    private var liveValues: AdminPreview {
        let account = AccountState.shared
        return AdminPreview(pro: account.isPremium, natal: account.natalChartUnlocked, forecast: account.forecast2027Unlocked,
            reports: account.compatibilityReportsAvailable ?? 0, questions: account.questionsAvailable ?? 0, streak: StreakStore.shared.current)
    }
    private func readLive() { values = liveValues }
    private func apply() {
        guard current, AdminPreviewStore.shared.set(values) else { return }
        values = AdminPreviewStore.shared.value ?? values
        message = "Local presentation preview is active."
    }
    private func close() {
        showsPro = false; showsQuestions = false; showsWelcome = false; paywall = nil; previewURL = nil
        cleanup(); dismiss()
    }
    private func cleanup() { staged.forEach { try? FileManager.default.removeItem(at: $0) }; staged = [] }
    private func reloadReading() {
        guard current, !refreshing else { return }
        refreshing = true
        Task {
            let sign = SunSign.name(month: profile.birthMonth, day: profile.birthDay)
            let reading = await DailyHoroscopeService.fetch(sign: sign, date: DailyHoroscopeService.dateKey())
            refreshing = false
            guard current else { return }
            message = reading == nil ? "The published reading isn't available yet. Your saved copy is kept." : "Today's published reading is cached."
        }
    }
    private func generate(_ kind: ReportKind) {
        guard current, !buildingPDF else { return }
        buildingPDF = true
        Task {
            defer { buildingPDF = false }
            let sample = Self.sampleProfile
            let document: ReportDocument?
            if kind == .compatibility {
                let date = Calendar(identifier: .gregorian).date(from: DateComponents(year: 1996, month: 4, day: 20))!
                document = PreparedCompatibilityReport(profile: sample, name: "Sample partner", birthday: date)?.document(prose: nil)
            } else {
                document = await PreparedPersonalReport.prepare(profile: sample, kind: kind)?.document(prose: nil)
            }
            guard current, !Task.isCancelled, let document else { return }
            let url = URL.cachesDirectory.appendingPathComponent("Orbitara-QA-\(UUID().uuidString).pdf")
            do {
                try ReportPDFWriter.write(document, to: url, style: ReportPDF.standardStyle)
                guard current else { try? FileManager.default.removeItem(at: url); return }
                staged.append(url); previewURL = url
            } catch {
                try? FileManager.default.removeItem(at: url)
                message = "Couldn't build the sample PDF. Please try again."
            }
        }
    }
    private static var sampleProfile: UserProfile {
        var sample = UserProfile()
        sample.name = "Sample reader"; sample.birthDay = 17; sample.birthMonth = 8; sample.birthYear = "1995"
        sample.birthTime = "08:40"; sample.birthPlace = "Mumbai, India"
        sample.latitude = 19.076; sample.longitude = 72.8777; sample.timeZoneId = "Asia/Kolkata"
        return sample
    }
}
