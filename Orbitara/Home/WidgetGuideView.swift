import SwiftUI

struct WidgetGuideView: View {
    var body: some View {
        List {
            Section("Your sky, at a glance") {
                Text("Keep your daily reading and the Moon close with an Orbitara widget.")
                Label("Touch and hold an empty area of your Home Screen.", systemImage: "1.circle")
                Label("Open Edit, then Add Widget.", systemImage: "2.circle")
                Label("Search for Orbitara and choose a size.", systemImage: "3.circle")
                Label("Tap Add Widget, then Done.", systemImage: "4.circle")
            }
            .listRowBackground(Color.card)
        }
        .scrollContentBackground(.hidden)
        .background(Color.canvas)
        .navigationTitle("Orbitara widgets")
    }
}
