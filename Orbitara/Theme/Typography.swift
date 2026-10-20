import SwiftUI

/// The same font files as the Android app (app/src/main/res/font), registered in
/// Config/Info.plist under UIAppFonts. Names are the files' PostScript names.
enum OrbitaraFont {
    /// Cormorant Garamond: serif headlines (Android: OrbitaraSerifFamily).
    static func serif(_ size: CGFloat, relativeTo style: Font.TextStyle = .largeTitle) -> Font {
        .custom("CormorantGaramond-Light", size: size, relativeTo: style)
    }

    /// Newsreader: long reads and the "i" note sheets (Android: OrbitaraNoteFamily).
    static func note(_ size: CGFloat, relativeTo style: Font.TextStyle = .body) -> Font {
        .custom("Newsreader16pt-Regular", size: size, relativeTo: style)
    }

    /// DM Sans: plain detail text and eyebrows (Android: OrbitaraSansFamily).
    static func sans(_ size: CGFloat, relativeTo style: Font.TextStyle = .body) -> Font {
        .custom("DMSans-9ptRegular", size: size, relativeTo: style)
    }

    /// Cinzel: the wordmark.
    static func wordmark(_ size: CGFloat, relativeTo style: Font.TextStyle = .title) -> Font {
        .custom("Cinzel-Regular", size: size, relativeTo: style)
    }
}
