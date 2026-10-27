import SwiftUI

/// Existing birth details stay fixed; missing details can be supplied once.
struct EditProfileView: View {
    let original: UserProfile
    @State private var draft: UserProfile
    @State private var showsTime = false
    @State private var showsPlace = false
    @State private var confirmsSave = false
    @Environment(\.dismiss) private var dismiss

    init(profile: UserProfile) {
        original = profile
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
                if original.birthTime.isEmpty || original.birthTime == "unknown" {
                    Button { showsTime = true } label: {
                        LabeledContent("Birth time", value: draft.birthTime.isEmpty ? "Add" : draft.birthTime)
                    }
                } else { LabeledContent("Birth time", value: original.birthTime) }
                if original.birthPlace.isEmpty || original.latitude == nil || original.longitude == nil || original.timeZoneId == nil {
                    Button { showsPlace = true } label: {
                        LabeledContent("Birth place", value: draft.birthPlace.isEmpty ? "Add" : draft.birthPlace)
                    }
                } else { LabeledContent("Birth place", value: original.birthPlace) }
            } header: { Text("Birth details") } footer: {
                Text("You can fill in missing details. Once saved, birth details are locked to keep your chart exact.")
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
                ProfileStore.shared.save(draft)
                dismiss()
            }
        } message: { Text("Check any new birth details carefully. They will be locked after saving.") }
    }
}
