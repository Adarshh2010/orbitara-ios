import FirebaseAnalytics
import FirebaseCrashlytics
import Foundation
import RevenueCat

@MainActor enum Telemetry {
    static func checkout(_ product: StoreProduct, surface: TelemetrySurface, completed: Bool, owner: String) {
        let amount = NSDecimalNumber(decimal: product.price).doubleValue
        let event = completed ? ProductEvent.purchased(surface, product: product.productIdentifier, amount: amount, currency: product.currencyCode)
            : ProductEvent.checkout(surface, product: product.productIdentifier, amount: amount, currency: product.currencyCode)
        if let event { shared.record(event, owner: owner) }
    }
    static func backend(_ measurement: BackendClient.Measurement) {
        guard let endpoint = TelemetryEndpoint(rawValue: measurement.path) else { return }
        shared.record(.backend(endpoint, status: measurement.status, milliseconds: measurement.milliseconds), owner: measurement.owner)
        if measurement.status == -1 { shared.report(endpoint.operation, .network, owner: measurement.owner) }
        else if measurement.status >= 500 { shared.report(endpoint.operation, .server, owner: measurement.owner) }
    }
    static let shared: TelemetryStore = {
        #if DEBUG
        let defaultEnabled = false
        #else
        let defaultEnabled = true
        #endif
        let storage = TelemetryStorage(directory: URL.applicationSupportDirectory.appendingPathComponent("ProductTelemetry", isDirectory: true))
        let adapter = TelemetryStore.Adapter(collection: { usage, diagnostics in
            Analytics.setConsent([.analyticsStorage: usage ? .granted : .denied, .adStorage: .denied, .adUserData: .denied, .adPersonalization: .denied])
            Analytics.setUserProperty("false", forName: "allow_ad_personalization_signals")
            Analytics.setAnalyticsCollectionEnabled(usage)
            Crashlytics.crashlytics().setCrashlyticsCollectionEnabled(diagnostics)
            if !diagnostics { Crashlytics.crashlytics().deleteUnsentReports() }
        }, identify: { identity in
            Analytics.setUserID(identity)
            Crashlytics.crashlytics().setUserID(identity ?? "")
        }, event: { event in
            Analytics.logEvent(event.name, parameters: event.parameters.mapValues(\.value))
        }, error: { operation, failure in
            let code = (TelemetryFailure.allCases.firstIndex(of: failure) ?? 0) + 1
            Crashlytics.crashlytics().record(error: NSError(domain: "Orbitara." + operation.rawValue, code: code,
                userInfo: [NSLocalizedDescriptionKey: failure.rawValue]))
        }, reset: { Analytics.resetAnalyticsData() })
        return TelemetryStore(defaults: .standard, storage: storage, defaultEnabled: defaultEnabled,
            account: { AuthService.shared.accountKey }, signedIn: { AuthService.shared.isSignedIn },
            day: { DailyHoroscopeService.dateKey() }, context: {
                var values: [String: TelemetryValue] = ["platform": .text("ios"), "source": .text("unknown"),
                    "appVersion": .text(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown"),
                    "locale": .text(Locale.current.identifier.replacingOccurrences(of: "_", with: "-")),
                    "tzOffsetMinutes": .integer(TimeZone.current.secondsFromGMT() / 60)]
                if let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String, let code = Int(build) { values["appVersionCode"] = .integer(code) }
                if let country = Locale.current.region?.identifier, country.count == 2 { values["country"] = .text(country) }
                return values
            }, adapter: adapter, send: { owner, batch in
                guard let data = try? JSONEncoder().encode(batch), let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
                return await BackendClient.send("events", method: "POST", json: json, timeout: 10, expectedAccount: owner)?.status
            })
    }()
}

extension OneTimeProduct {
    var telemetrySurface: TelemetrySurface {
        switch self { case .natalChart: .natal; case .compatibilityReport: .compatibility; case .year2027: .year2027; case .partnerChange: .partner }
    }
}
