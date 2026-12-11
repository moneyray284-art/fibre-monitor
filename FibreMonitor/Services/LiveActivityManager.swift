import Foundation
#if canImport(ActivityKit)
import ActivityKit

@MainActor
@available(iOS 16.1, *)
public final class LiveActivityManager {
    public static let shared = LiveActivityManager()

    private struct UpdateRequest {
        let enabled: Bool
        let connected: Bool
        let routerName: String
        let downloadMbps: Double
        let uploadMbps: Double
        let todayTotalBytes: UInt64
        let rxPowerDbm: Double?
        let onlineClientCount: Int
        let speedTestActive: Bool
        let force: Bool
    }

    private enum PendingAction {
        case update(UpdateRequest)
        case endAll
    }

    private var lastUpdate = Date.distantPast
    private var lastSpeedTestActive = false
    private var drainTask: Task<Void, Never>?
    private var pendingAction: PendingAction?
    private var endGeneration: UInt64 = 0

    private init() {}

    public func update(
        enabled: Bool,
        connected: Bool,
        routerName: String,
        downloadMbps: Double,
        uploadMbps: Double,
        todayTotalBytes: UInt64,
        rxPowerDbm: Double?,
        onlineClientCount: Int,
        speedTestActive: Bool,
        force: Bool = false
    ) async {
        let mergedForce: Bool
        if case .update(let existing) = pendingAction {
            mergedForce = force || existing.force
        } else {
            mergedForce = force
        }
        let request = UpdateRequest(
            enabled: enabled,
            connected: connected,
            routerName: routerName,
            downloadMbps: downloadMbps,
            uploadMbps: uploadMbps,
            todayTotalBytes: todayTotalBytes,
            rxPowerDbm: rxPowerDbm,
            onlineClientCount: onlineClientCount,
            speedTestActive: speedTestActive,
            force: mergedForce
        )
        pendingAction = .update(request)
        ensureDrainTask()
        await drainTask?.value
    }

    public func endAll() async {
        endGeneration &+= 1
        pendingAction = .endAll
        ensureDrainTask()
        await drainTask?.value
    }

    private func ensureDrainTask() {
        guard drainTask == nil else { return }
        drainTask = Task { @MainActor [weak self] in
            guard let self else { return }
            while let action = self.pendingAction {
                self.pendingAction = nil
                switch action {
                case .update(let request):
                    await self.apply(request)
                case .endAll:
                    await self.performEndAll()
                }
            }
            self.drainTask = nil
        }
    }

    private func performEndAll() async {
        lastUpdate = .distantPast
        lastSpeedTestActive = false
        for activity in Activity<LinkWaveActivityAttributes>.activities {
            await activity.end(using: nil, dismissalPolicy: .immediate)
        }
    }

    private func apply(_ request: UpdateRequest) async {
        let startGeneration = endGeneration
        guard request.enabled, request.connected, ActivityAuthorizationInfo().areActivitiesEnabled else {
            await performEndAll()
            return
        }

        let safeDownloadMbps = request.downloadMbps.isFinite ? max(0, request.downloadMbps) : 0
        let safeUploadMbps = request.uploadMbps.isFinite ? max(0, request.uploadMbps) : 0
        let attrs = LinkWaveActivityAttributes(routerName: request.routerName)
        let state = LinkWaveActivityAttributes.ContentState(
            downloadRateBytesPerSec: safeDownloadMbps * 125_000,
            uploadRateBytesPerSec: safeUploadMbps * 125_000,
            todayTotalBytes: request.todayTotalBytes,
            rxPowerDbm: request.rxPowerDbm,
            onlineClientCount: request.onlineClientCount,
            isSpeedTestActive: request.speedTestActive,
            speedTestPhase: request.speedTestActive ? "Speed Test running" : nil,
            updatedAt: Date()
        )

        var activities = Activity<LinkWaveActivityAttributes>.activities
        let nameChanged = activities.contains { $0.attributes.routerName != request.routerName }
        if nameChanged || activities.count > 1 {
            for activity in activities {
                await activity.end(using: nil, dismissalPolicy: .immediate)
            }
            activities = []
        }

        guard startGeneration == endGeneration else { return }

        if activities.isEmpty {
            do {
                _ = try Activity.request(attributes: attrs, contentState: state, pushType: nil)
                lastUpdate = Date()
                lastSpeedTestActive = request.speedTestActive
            } catch {
                // System may reject Live Activity creation when backgrounded or over quota.
            }
            return
        }

        let speedTestChanged = request.speedTestActive != lastSpeedTestActive
        if request.force || speedTestChanged || request.speedTestActive || Date().timeIntervalSince(lastUpdate) >= 3 {
            for activity in activities {
                guard startGeneration == endGeneration else { return }
                await activity.update(using: state)
            }
            lastUpdate = Date()
            lastSpeedTestActive = request.speedTestActive
        }
    }
}
#endif
