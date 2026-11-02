import SwiftUI

/// Existing birth details stay fixed; missing details can be supplied once.
struct EditProfileView: View {
    @State private var original: UserProfile
    @State private var owner: String
    @State private var saveError: String?
    @State private var draft: UserProfile
    @State private var showsTime = false
    @State private var showsPlace = false
    @State private var confirmsSave = false
    @Environment(\.dismiss) private var dismiss

    init(profile: UserProfile) {
        _original = State(initialValue: profile)
        _owner = State(initialValue: AuthService.shared.accountKey)
        _draft = State(initialValue: profile)
    }

    private var validName: Bool {
        let name = normalizeDisplayName(draft.name)
        return !name.isEmpty && name.count <= 40
    }

    var body: some View {
        Form {
            Section("Name") {
                TextField("Your name", text: $draft.name).textContentType(.name)
                if !validName { Text("Use a name between 1 and 40 characters.").font(.footnote) }
            }
            .listRowBackground(Color.card)
            Section {
                LabeledContent("Date of birth", value: "\(original.birthDay)/\(original.birthMonth)/\(original.birthYear)")
                if original.mayAddBirthTime {
                    Button { showsTime = true } label: {
                        LabeledContent("Birth time", value: draft.birthTime.isEmpty ? "Add" : draft.birthTime)
                    }
                } else { LabeledContent("Birth time", value: original.birthTime) }
                if original.mayAddBirthPlace {
                    Button { showsPlace = true } label: {
                        LabeledContent("Birth place", value: draft.birthPlace.isEmpty ? "Add" : draft.birthPlace)
                    }
                } else { LabeledContent("Birth place", value: original.birthPlace) }
            } header: { Text("Birth details") } footer: {
                Text("Birth details are locked once saved.")
            }
            .listRowBackground(Color.card)
        }
        .scrollContentBackground(.hidden)
        .background(Color.canvas)
        .navigationTitle("Edit profile")
        .tint(.gold)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { confirmsSave = true }.disabled(!validName || draft == original)
            }
        }
        .sheet(isPresented: $showsTime) {
            NavigationStack {
                BirthTimeView(profile: $draft) { showsTime = false }
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { showsTime = false } } }
            }
        }
        .sheet(isPresented: $showsPlace) {
            NavigationStack {
                BirthPlaceView(profile: $draft) { showsPlace = false }
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { showsPlace = false } } }
            }
        }
        .confirmationDialog("Save these details?", isPresented: $confirmsSave, titleVisibility: .visible) {
            Button("Save profile") {
                guard validName else { return }
                do {
                    try ProfileStore.shared.saveEdits(draft, original: original, expectedAccount: owner)
                    dismiss()
                } catch { saveError = error.localizedDescription }
            }
        } message: { Text("Check any new birth details carefully. They will be locked after saving.") }
        .alert("Couldn’t save profile", isPresented: Binding(get: { saveError != nil }, set: { if !$0 { saveError = nil } })) {
            Button("OK", role: .cancel) { saveError = nil }
        } message: { Text(saveError ?? "Please try again.") }
        .onChange(of: AuthService.shared.accountKey) {
            showsTime = false; showsPlace = false; confirmsSave = false
            dismiss()
        }
    }
}
