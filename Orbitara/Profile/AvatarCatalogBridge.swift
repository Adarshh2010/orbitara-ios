import OrbitaraCore

struct PortraitChoice: Identifiable, Equatable {
    let id: String
    let title: String
}

enum AvatarCatalogBridge {
    static let choices = AvatarCatalog.shared.allAvatars.map { PortraitChoice(id: $0.id, title: $0.title) }
    static func contains(_ id: String) -> Bool { choices.contains { $0.id == id } }
    static func randomID(_ gender: String) -> String { AvatarCatalog.shared.getRandomAvatarId(gender: gender) }
    static func resolvedID(_ id: String) -> String { AvatarCatalog.shared.getAvatar(id: id).id }
}
