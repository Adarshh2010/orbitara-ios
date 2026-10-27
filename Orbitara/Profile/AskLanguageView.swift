import SwiftUI

/// Ask's language preference; daily content and menus remain in English, as on Android.
enum ReadingPreferences {
    static let key = "orbitara.ask.language"
    static let languages = ["English", "Hinglish", "Hindi", "Spanish", "French", "German", "Portuguese"]

    static var language: String {
        if let saved = UserDefaults.standard.string(forKey: key), languages.contains(saved) { return saved }
        let inIndia = Locale.current.region?.identifier == "IN"
            || ["Asia/Kolkata", "Asia/Calcutta"].contains(TimeZone.current.identifier)
        let initial = ProfileStore.shared.profile == nil && inIndia ? "Hinglish" : "English"
        UserDefaults.standard.set(initial, forKey: key)
        return initial
    }
}

struct AskLanguageView: View {
    @AppStorage(ReadingPreferences.key) private var language = ReadingPreferences.language

    var body: some View {
        List {
            Section {
                ForEach(ReadingPreferences.languages, id: \.self) { value in
                    Button { language = value } label: {
                        HStack {
                            Text(value).foregroundStyle(.ink)
                            Spacer()
                            if value == language { Image(systemName: "checkmark").foregroundStyle(.gold) }
                        }
                    }
                    .accessibilityAddTraits(value == language ? .isSelected : [])
                }
            } footer: {
                Text("New Ask answers use the language you pick. Menus and daily readings stay in English.")
            }
            .listRowBackground(Color.card)
        }
        .scrollContentBackground(.hidden)
        .background(Color.canvas)
        .navigationTitle("Ask language")
        .sensoryFeedback(.selection, trigger: language)
    }
}
