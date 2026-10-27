import SwiftUI

/// Widget palette: the app's paper and night, so a widget reads as Orbitara at a glance.
enum Palette {
    static let paper = Color(red: 0.96, green: 0.94, blue: 0.90)
    static let night = Color(red: 0.04, green: 0.04, blue: 0.07)
    static let gold = Color(red: 0.72, green: 0.58, blue: 0.33)

    static func ink(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(red: 0.93, green: 0.89, blue: 0.82) : Color(red: 0.16, green: 0.13, blue: 0.10)
    }

    static func muted(_ scheme: ColorScheme) -> Color { ink(scheme).opacity(0.6) }
}

