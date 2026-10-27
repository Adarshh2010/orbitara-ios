import SwiftUI

struct AnnouncementCard: View {
    let announcement: RemoteConfigSnapshot.Announcement
    @Environment(AppRouter.self) private var router
    @Environment(\.openURL) private var openURL

    private var appURL: URL? {
        guard let link = announcement.link, let url = URL(string: link), AppLink.parse(url) != nil else { return nil }
        return url
    }

    var body: some View {
        TodayCard {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 8) {
                    Eyebrow(announcement.isUrgent ? "Important" : "From Orbitara",
                        color: announcement.level.lowercased() == "critical" ? .red : .gold)
                    if !announcement.title.isEmpty {
                        Text(announcement.title).textStyle(.todayBody.size(16).weight(.semibold)).foregroundStyle(.ink)
                            .accessibilityAddTraits(.isHeader)
                    }
                    if !announcement.body.isEmpty {
                        Text(announcement.body).textStyle(.todayBody.size(15, lineHeight: 22)).foregroundStyle(.inkSecondary)
                    }
                    if appURL != nil || RemoteConfigSnapshot.webURL(announcement.link) != nil {
                        Button("Learn more") {
                            if let appURL { router.open(appURL) }
                            else if let url = RemoteConfigSnapshot.webURL(announcement.link) { openURL(url) }
                        }
                        .textStyle(.todayCaption.weight(.semibold)).tint(.gold).frame(minHeight: 44)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
                Button { RemoteConfigStore.shared.dismissAnnouncement(announcement) } label: {
                    Image(systemName: "xmark").foregroundStyle(.inkMuted).frame(width: 44, height: 44)
                }.accessibilityLabel("Dismiss announcement")
            }
        }
    }
}
