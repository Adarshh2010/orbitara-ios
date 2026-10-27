import SwiftUI

/// Android's curated portrait catalog, presented in a native sheet. No photo upload/permission.
struct PortraitPickerView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var owner = AuthService.shared.accountKey
    @State private var failure: String?
    @State private var selectionCount = 0

    private var profiles: ProfileStore { .shared }
    private var selectedID: String { AvatarCatalogBridge.resolvedID(profiles.profile?.avatarId ?? "") }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Text("This picture appears on your profile.")
                        .textStyle(.todayBody).foregroundStyle(.inkSecondary)
                    if let failure {
                        Text(failure).textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                            .accessibilityAddTraits(.updatesFrequently)
                    }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 132 : 76), spacing: 14)], spacing: 20) {
                        ForEach(AvatarCatalogBridge.choices) { choice in
                            Button {
                                if profiles.updateAvatar(choice.id, expectedAccount: owner) {
                                    selectionCount += 1
                                    dismiss()
                                } else {
                                    failure = "Your profile changed. Close this page and open it again."
                                }
                            } label: {
                                VStack(spacing: 8) {
                                    Image(choice.id)
                                        .resizable().scaledToFill()
                                        .frame(width: 64, height: 64).clipShape(Circle())
                                        .overlay(Circle().strokeBorder(choice.id == selectedID ? Color.gold : Color.hairline,
                                                                      lineWidth: choice.id == selectedID ? 2.5 : 1))
                                        .overlay(alignment: .bottomTrailing) {
                                            if choice.id == selectedID {
                                                Image(systemName: "checkmark.circle.fill")
                                                    .font(.system(size: 20)).foregroundStyle(Color.ink, Color.gold)
                                            }
                                        }
                                    Text(choice.title).textStyle(.todayCaption)
                                        .foregroundStyle(choice.id == selectedID ? Color.gold : Color.inkSecondary)
                                        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                                }
                                .frame(maxWidth: .infinity, minHeight: 100, alignment: .top)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(choice.title)
                            .accessibilityAddTraits(choice.id == selectedID ? .isSelected : [])
                            .accessibilityHint("Use this portrait")
                        }
                    }
                }
                .padding(24)
            }
            .background(Color.canvas)
            .navigationTitle("Choose a portrait")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .tint(.gold)
            .sensoryFeedback(.selection, trigger: selectionCount)
            .onChange(of: AuthService.shared.accountKey) { dismiss() }
        }
    }
}
