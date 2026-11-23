import ActivityKit
import Foundation
import UIKit

@MainActor final class SkyActivityDriver: SkyActivityClient {
    var changed: (() -> Void)?
    var authorizationChanged: ((Bool) -> Void)?
    private var activityObserver: Task<Void, Never>?
    private var authorizationObserver: Task<Void, Never>?
    private var stateObservers: [String: Task<Void, Never>] = [:]
    func observe() {
        guard activityObserver == nil else { return }
        for activity in Activity<SkyActivityAttributes>.activities { observe(activity) }
        activityObserver = Task { [weak self] in
            for await activity in Activity<SkyActivityAttributes>.activityUpdates {
                guard !Task.isCancelled else { return }
                self?.observe(activity); self?.changed?()
            }
        }
        authorizationObserver = Task { [weak self] in
            for await enabled in ActivityAuthorizationInfo().activityEnablementUpdates {
                guard !Task.isCancelled else { return }
                self?.authorizationChanged?(enabled)
            }
        }
    }
    private func observe(_ activity: Activity<SkyActivityAttributes>) {
        guard stateObservers[activity.id] == nil else { return }
        stateObservers[activity.id] = Task { [weak self] in
            for await state in activity.activityStateUpdates {
                guard !Task.isCancelled else { return }
                self?.changed?()
                if state == .ended || state == .dismissed { self?.stateObservers.removeValue(forKey: activity.id); return }
            }
        }
    }
    var authorized: Bool { ActivityAuthorizationInfo().areActivitiesEnabled }
    var foreground: Bool { UIApplication.shared.applicationState == .active }
    func records() -> [SkyActivityRecord] {
        Activity<SkyActivityAttributes>.activities.filter { $0.activityState == .active || $0.activityState == .stale }.map { Self.record($0) }
    }
    private static func record(_ activity: Activity<SkyActivityAttributes>) -> SkyActivityRecord {
        SkyActivityRecord(id: activity.id, ownerTag: activity.attributes.ownerTag, target: activity.attributes.target,
            startedAt: activity.attributes.startedAt, endsAt: activity.attributes.endsAt, snapshot: activity.content.state)
    }
    func request(ownerTag: String, snapshot: SkyLiveSnapshot, startedAt: Date) throws -> SkyActivityRecord {
        let attributes = SkyActivityAttributes(ownerTag: ownerTag, target: snapshot.target, startedAt: startedAt, endsAt: snapshot.endDate)
        do {
            let activity = try Activity.request(attributes: attributes, content: ActivityContent(state: snapshot, staleDate: snapshot.staleDate), pushType: nil)
            Telemetry.shared.record(.feature(.skyLive), owner: AuthService.shared.accountKey)
            return Self.record(activity)
        } catch {
            Telemetry.shared.report(.liveActivity, .unavailable, owner: AuthService.shared.accountKey)
            throw error
        }
    }
    func update(id: String, snapshot: SkyLiveSnapshot) async {
        guard let activity = Activity<SkyActivityAttributes>.activities.first(where: { $0.id == id }) else { return }
        await activity.update(ActivityContent(state: snapshot, staleDate: snapshot.staleDate))
    }
    func end(id: String) async {
        guard let activity = Activity<SkyActivityAttributes>.activities.first(where: { $0.id == id }) else { return }
        await activity.end(nil, dismissalPolicy: .immediate)
    }
}
