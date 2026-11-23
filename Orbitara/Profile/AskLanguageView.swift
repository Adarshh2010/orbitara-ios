import SwiftUI

/// Ask's language preference; daily content and menus remain in English, as on Android.
enum ReadingPreferences {
    static let key = "orbitara.ask.language"
    static let languages = ["English", "Hinglish", "Hindi", "Spanish", "French", "German", "Portuguese"]

    static var language: String {
        if let saved = UserDefaults.standard.string(forKey: key), languages.contains(saved) { return saved }
        let inIndia = Locale.current.region?.identifier == "IN"
            || ["Asia/Kolkata", "Asia/Calcutta"].contains(TimeZone.current.identifier)
        let regional = defaultLanguage(country: inIndia ? "IN" : Locale.current.region?.identifier,
                                       phoneLanguage: Locale.current.language.languageCode?.identifier)
        let initial = ProfileStore.shared.profile == nil && languages.contains(regional) ? regional : "English"
        UserDefaults.standard.set(initial, forKey: key)
        return initial
    }

    /// The language a reader starts with before they pick one (Android: AskLanguageDefault):
    /// Hinglish in India, the country's own language where one is spoken (French in France,
    /// Spanish in Spain and Latin America, German, Portuguese), the phone's language in a
    /// country with several, English everywhere else.
    static func defaultLanguage(country: String?, phoneLanguage: String?) -> String {
        let iso = (country ?? "").uppercased()
        if iso == "IN" { return "Hinglish" }
        if ["FR", "MC", "LU", "SN", "CI", "CM", "ML", "BF", "NE", "TG", "BJ", "GA", "CG", "CD", "MG", "HT"].contains(iso) { return "French" }
        if ["ES", "MX", "AR", "CO", "CL", "PE", "VE", "EC", "GT", "CU", "BO", "DO", "HN", "PY", "SV", "NI", "CR", "PA", "UY", "PR", "GQ"].contains(iso) { return "Spanish" }
        if ["DE", "AT", "LI"].contains(iso) { return "German" }
        if ["PT", "BR", "AO", "MZ", "CV", "GW", "ST", "TL"].contains(iso) { return "Portuguese" }
        switch (phoneLanguage ?? "").lowercased().prefix(2) {
        case "fr": return "French"
        case "es": return "Spanish"
        case "de": return "German"
        case "pt": return "Portuguese"
        default: return "English"
        }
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
