import MapKit
import SwiftUI

/// The birth place (Android: ui/onboarding/BirthPlaceScreen.kt). Searched with Apple Maps instead
/// of Android's Geoapify list: native, no key, and it returns the coordinates and time zone the
/// chart is cast from. A picked place is confirmed on a small map.
struct BirthPlaceView: View {
    @Binding var profile: UserProfile
    let onNext: () -> Void

    @State private var query = ""
    @State private var search = PlaceSearch()
    @State private var resolving = false
    @FocusState private var searching: Bool

    private static let popularIndia = ["Mumbai, India", "Delhi, India", "Bengaluru, India", "Hyderabad, India", "Chennai, India", "Kolkata, India", "Pune, India"]
    private static let popularWorld = ["New York, USA", "London, UK", "Dubai, UAE", "Singapore", "Tokyo, Japan", "San Francisco, USA", "Toronto, Canada", "Sydney, Australia"]

    private var confirmed: Bool { !profile.birthPlace.isEmpty && profile.latitude != nil }

    var body: some View {
        OnboardingQuestion(eyebrow: "Place of arrival", headline: "Where were you born?") {
            VStack(spacing: 16) {
                searchField
                if confirmed, !searching {
                    confirmedPlace
                } else if query.trimmingCharacters(in: .whitespaces).count >= 2 {
                    suggestions
                } else {
                    popular
                }
            }
            .frame(maxWidth: 420)
        } button: {
            ContinueButton(enabled: confirmed && !resolving, action: onNext)
        }
        .onChange(of: query) { _, q in search.update(q) }
    }

    private var searchField: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.inkMuted)
            TextField("", text: $query, prompt: Text("Search city... e.g. Mumbai, New York, London").foregroundStyle(.inkMuted))
                .textStyle(.bodyMedium)
                .foregroundStyle(.ink)
                .tint(.gold)
                .textContentType(.addressCity)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .focused($searching)
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.inkMuted)
                }
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 52)
        .background(Color.card, in: shape)
        .overlay(shape.strokeBorder(searching ? Color.gold.opacity(0.6) : Color.hairline, lineWidth: 1))
    }

    private var suggestions: some View {
        VStack(spacing: 0) {
            ForEach(search.results, id: \.self) { result in
                Button {
                    choose(result)
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(result.title)
                            .textStyle(.todayBody.weight(.medium))
                            .foregroundStyle(.ink)
                        if !result.subtitle.isEmpty {
                            Text(result.subtitle)
                                .textStyle(.todayCaption)
                                .foregroundStyle(.inkSecondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 12)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Hairline()
            }
        }
    }

    private var popular: some View {
        VStack(alignment: .leading, spacing: 12) {
            Eyebrow("Popular cities")
            ForEach([Self.popularIndia, Self.popularWorld], id: \.self) { group in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(group, id: \.self) { city in
                            Button(city) { choose(named: city) }
                                .textStyle(.bodySmall.weight(.medium))
                                .foregroundStyle(.ink)
                                .padding(.horizontal, 14)
                                .frame(height: 36)
                                .overlay(Capsule().strokeBorder(Color.hairline, lineWidth: 0.8))
                                .buttonStyle(.orbitaraPress)
                        }
                    }
                }
            }
        }
    }

    private var confirmedPlace: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        let parts = profile.birthPlace.split(separator: ",", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
        let coordinate = CLLocationCoordinate2D(latitude: profile.latitude ?? 0, longitude: profile.longitude ?? 0)
        return VStack(alignment: .leading, spacing: 0) {
            Map(initialPosition: .region(MKCoordinateRegion(center: coordinate, span: MKCoordinateSpan(latitudeDelta: 0.6, longitudeDelta: 0.6))), interactionModes: []) {
                Marker(parts.first ?? profile.birthPlace, coordinate: coordinate)
                    .tint(.gold)
            }
            .frame(height: 150)
            .id("\(coordinate.latitude),\(coordinate.longitude)")
            VStack(alignment: .leading, spacing: 4) {
                Text(parts.first ?? profile.birthPlace)
                    .textStyle(OrbitaraTextStyle(face: .serif, weight: .regular, size: 26, lineHeight: 30, tracking: 0))
                    .foregroundStyle(.ink)
                if parts.count > 1 {
                    Text(parts[1])
                        .textStyle(.todayCaption)
                        .foregroundStyle(.inkSecondary)
                }
                Text("Geographic coordinates determine your rising sign and the precise placement of your astrological houses.")
                    .textStyle(.todayCaption)
                    .foregroundStyle(.inkMuted)
                    .padding(.top, 8)
            }
            .padding(18)
        }
        .background(Color.card, in: shape)
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.hairline, lineWidth: 1))
    }

    private func choose(_ completion: MKLocalSearchCompletion) {
        Task { await resolve(MKLocalSearch.Request(completion: completion), display: [completion.title, completion.subtitle].filter { !$0.isEmpty }.joined(separator: ", ")) }
    }

    private func choose(named city: String) {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = city
        request.resultTypes = .address
        Task { await resolve(request, display: city) }
    }

    private func resolve(_ request: MKLocalSearch.Request, display: String) async {
        resolving = true
        defer { resolving = false }
        guard let item = try? await MKLocalSearch(request: request).start().mapItems.first else { return }
        profile.birthPlace = display
        profile.latitude = item.placemark.coordinate.latitude
        profile.longitude = item.placemark.coordinate.longitude
        profile.timeZoneId = item.timeZone?.identifier
        searching = false
        query = ""
    }
}

/// Apple Maps place suggestions as the reader types.
@Observable
final class PlaceSearch: NSObject, MKLocalSearchCompleterDelegate {
    private(set) var results: [MKLocalSearchCompletion] = []
    @ObservationIgnored private let completer = MKLocalSearchCompleter()

    override init() {
        super.init()
        completer.resultTypes = .address
        completer.delegate = self
    }

    func update(_ query: String) {
        let q = query.trimmingCharacters(in: .whitespaces)
        if q.count < 2 {
            results = []
        } else {
            completer.queryFragment = q
        }
    }

    nonisolated func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        let found = Array(completer.results.prefix(15))
        Task { @MainActor in self.results = found }
    }

    nonisolated func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {}
}
