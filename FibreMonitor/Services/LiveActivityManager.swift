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
        let snapshot: RouterSnapshot?
        let speedTestActive: Bool
        let force: Bool
    }

    private var lastUpdate = Date.distantPast
    private var lastSpeedTestActive = false
    private var isProcessing = false
    private var pendingRequest: UpdateRequest?
    private var endGeneration: UInt64 = 0

    private init() {}

    public func update(
        enabled: Bool,
        connected: Bool,
        routerName: String,
        downloadMbps: Double,
        uploadMbps: Double,
        snapshot: RouterSnapshot?,
        speedTestActive: Bool,
        force: Bool = false
    ) async {
        let request = UpdateRequest(
            enabled: enabled,
            connected: connected,
            routerName: routerName,
            downloadMbps: downloadMbps,
            uploadMbps: uploadMbps,
            snapshot: snapshot,
            speedTestActive: speedTestActive,
            force: force
        )
        if isProcessing {
            let mergedForce = force || (pendingRequest?.force ?? false)
            pendingRequest = UpdateRequest(
                enabled: request.enabled,
                connected: request.connected,
                routerName: request.routerName,
                downloadMbps: request.downloadMbps,
                uploadMbps: request.uploadMbps,
                snapshot: request.snapshot,
                speedTestActive: request.speedTestActive,
                force: mergedForce
            )
            return
        }
        isProcessing = true
        defer { isProcessing = false }

        var current: UpdateRequest? = request
        while let next = current {
            pendingRequest = nil
            await apply(next)
            current = pendingRequest
        }
    }

    public func endAll() async {
        endGeneration &+= 1
        pendingRequest = nil
        lastUpdate = .distantPast
        lastSpeedTestActive = false
        for activity in Activity<LinkWaveActivityAttributes>.activities {
            await activity.end(using: nil, dismissalPolicy: .immediate)
        }
    }

    private func apply(_ request: UpdateRequest) async {
        let startGeneration = endGeneration
        guard request.enabled, request.connected, ActivityAuthorizationInfo().areActivitiesEnabled else {
            await endAll()
            return
        }

        let safeDownloadMbps = request.downloadMbps.isFinite ? max(0, request.downloadMbps) : 0
        let safeUploadMbps = request.uploadMbps.isFinite ? max(0, request.uploadMbps) : 0
        let attrs = LinkWaveActivityAttributes(routerName: request.routerName)
        let state = LinkWaveActivityAttributes.ContentState(
            downloadRateBytesPerSec: safeDownloadMbps * 125_000,
            uploadRateBytesPerSec: safeUploadMbps * 125_000,
            todayTotalBytes: request.snapshot?.todayTotalBytes ?? 0,
            rxPowerDbm: request.snapshot?.rxPowerDbm,
            onlineClientCount: request.snapshot?.onlineClientCount ?? 0,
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

        if activities.isEmpty {
            guard startGeneration == endGeneration else { return }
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
                await activity.update(using: state)
            }
            lastUpdate = Date()
            lastSpeedTestActive = request.speedTestActive
        }
    }
}
#endif
