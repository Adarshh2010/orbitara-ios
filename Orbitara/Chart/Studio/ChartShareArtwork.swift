import SwiftUI
import UIKit

/// Fixed artifact typography; preview, Files and the share sheet receive the same PNG bytes.
struct ChartShareArtwork: View {
    let chart: ChartSnapshot
    let name: String
    let wallpaper: Bool
    let night: Bool
    let includeName: Bool
    let wheel: UIImage?
    let reference: String?

    private var placements: [(String, String)] {
        [("Sun", chart.sun), chart.moon.map { ("Moon", $0) }, chart.rising.map { ("Rising", $0) }].compactMap { $0 }
    }
    var body: some View {
        ZStack {
            Color.canvas
            EngravedSky(plate: SkyPlate.forSign(chart.sun), placement: .center, intensity: wallpaper ? 0.9 : 0.35,
                        grain: false, staticContent: true)
                .frame(width: 328, height: wallpaper ? 300 : 230)
                .offset(y: wallpaper ? -5 : -35)
            if wallpaper {
                VStack(spacing: 0) {
                    Spacer().frame(height: 472)
                    three
                    Image("OrbitaraLogo").renderingMode(.template).resizable().scaledToFit().foregroundStyle(.gold).frame(width: 18, height: 18).padding(.top, 36)
                    wordmark.padding(.top, 10)
                    Spacer()
                }.padding(.horizontal, 32)
            } else {
                ZStack(alignment: .topLeading) {
                    HStack(spacing: 8) {
                        Image("OrbitaraLogo").renderingMode(.template).resizable().scaledToFit().foregroundStyle(.gold).frame(width: 22, height: 18)
                        Text("ORBITARA").font(Font(OrbitaraFont.uiFont(.wordmark, .regular, size: 11))).tracking(3)
                    }.offset(x: 32, y: 94)
                    Text("BIRTH CHART").font(Font(OrbitaraFont.uiFont(.sans, .medium, size: 10))).tracking(2)
                        .foregroundStyle(.inkMuted).offset(x: 32, y: 128)
                    Text(includeName ? name : "My birth chart")
                        .font(Font(OrbitaraFont.uiFont(.serif, .regular, size: 35)))
                        .lineLimit(1).minimumScaleFactor(0.5).frame(width: 296, height: 44, alignment: .topLeading)
                        .offset(x: 32, y: 151)
                    if let wheel {
                        Image(uiImage: wheel).resizable().scaledToFit().frame(width: 232, height: 232).offset(x: 64, y: 190)
                    }
                    three.frame(width: 296).offset(x: 32, y: 438)
                    if let reference {
                        Text(reference).font(Font(OrbitaraFont.uiFont(.sans, .regular, size: 7)))
                            .foregroundStyle(.inkSecondary).frame(width: 296, height: 22, alignment: .topLeading)
                            .offset(x: 32, y: 479)
                    }
                    Hairline().frame(width: 296).offset(x: 32, y: 503)
                    Text("Get your birth chart free").font(Font(OrbitaraFont.uiFont(.sans, .medium, size: 10)))
                        .foregroundStyle(.gold).offset(x: 32, y: 512)
                }.frame(width: 360, height: 640)

            }
        }
        .foregroundStyle(.ink).environment(\.colorScheme, night ? .dark : .light)
        .environment(\.dynamicTypeSize, .large)
        .frame(width: 360, height: 640).clipped()
    }
    private var three: some View {
        HStack(alignment: .top, spacing: 12) {
            ForEach(Array(placements.enumerated()), id: \.offset) { _, item in
                VStack(alignment: wallpaper ? .center : .leading, spacing: 10) {
                    Text(item.0.uppercased()).font(Font(OrbitaraFont.uiFont(.sans, .medium, size: 9))).tracking(1.5).foregroundStyle(.inkMuted)
                    Text(item.1).font(Font(OrbitaraFont.uiFont(.serif, .regular, size: 20)))
                        .lineLimit(1).minimumScaleFactor(0.65)
                }.frame(maxWidth: .infinity, alignment: wallpaper ? .center : .leading)
            }
        }
    }
    private var wordmark: some View {
        Text("ORBITARA").font(Font(OrbitaraFont.uiFont(.wordmark, .regular, size: 9)))
            .tracking(3).foregroundStyle(.gold)
    }
}
