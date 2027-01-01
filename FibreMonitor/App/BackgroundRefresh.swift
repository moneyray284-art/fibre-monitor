import BackgroundTasks
import UIKit

@MainActor
final class LinkWaveAppDelegate: NSObject, UIApplicationDelegate {
    static let refreshIdentifier = "com.linkwave.refresh"

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: Self.refreshIdentifier, using: nil) { task in
            guard let refreshTask = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            Task { @MainActor in
                LinkWaveBackgroundRefresh.handle(refreshTask)
            }
        }
        LinkWaveBackgroundRefresh.scheduleNext()
        return true
    }
}

enum UsageSyncOutcome: Equatable, Sendable {
    case synced(todayTotalBytes: UInt64)
    case notOnWiFi
    case notConfigured
    case failed

    var backgroundTaskSucceeded: Bool {
        switch self {
        case .synced, .notOnWiFi:
            return true
        case .notConfigured, .failed:
            return false
        }
    }

    var dialogText: String {
        switch self {
        case .synced(let totalBytes):
            let formatted = ByteCountFormatter.string(fromByteCount: Int64(min(totalBytes, UInt64(Int64.max))), countStyle: .decimal)
            return "Synced router usage. Today: \(formatted)."
        case .notOnWiFi:
            return "Skipped router sync because this device is not on Wi-Fi."
        case .notConfigured:
            return "Configure a Huawei ONT router in LinkWave first."
        case .failed:
            return "Could not reach your router to sync usage."
        }
    }
}

@MainActor
enum LinkWaveBackgroundRefresh {
    static func scheduleNext() {
        let request = BGAppRefreshTaskRequest(identifier: LinkWaveAppDelegate.refreshIdentifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            // iOS may defer or reject a refresh request when background refresh is unavailable.
        }
    }

    static func handle(_ task: BGAppRefreshTask) {
        scheduleNext()
        let completion = BackgroundTaskCompletion(task: task)
        let work = Task { @MainActor in
            let outcome = await syncUsageSnapshot()
            completion.finish(success: outcome.backgroundTaskSucceeded)
        }
        task.expirationHandler = {
            work.cancel()
            completion.finish(success: false)
        }
    }

    static func syncUsageSnapshot() async -> UsageSyncOutcome {
        let settings = SettingsStore.shared
        guard let profile = settings.activeProfile,
              profile.resolvedRouterType == .huaweiONT,
              settings.isConfigured else { return .notConfigured }

        // Skip router polling immediately when off Wi-Fi so background tasks finish
        // cleanly instead of waiting for local-network timeouts.
        guard LocalWiFiAddress.currentIPv4Address() != nil else { return .notOnWiFi }

        // If the app is active in the foreground and live polling just recorded counters,
        // reuse that reading instead of opening a competing Huawei login session.
        if UIApplication.shared.applicationState == .active,
           let lastSample = settings.lastTrafficSampleDate(for: profile.id),
           Date().timeIntervalSince(lastSample) <= 15 {
            let now = Date()
            settings.refreshUsageSummaryForCurrentLocalDay()
            let summary = settings.dataUsageSummary
            RouterSnapshotCache.updateUsage(
                summary: summary,
                routerProfileID: profile.id.uuidString,
                routerHost: profile.host,
                at: now
            )
            let todaySum = summary.todayDownloadBytes.addingReportingOverflow(summary.todayUploadBytes)
            let todayTotal = todaySum.overflow ? UInt64.max : todaySum.partialValue
            return .synced(todayTotalBytes: todayTotal)
        }

        let provider = RouterProviderFactory.make(
            profile: profile,
            credentials: settings.credentials,
            transport: URLSessionOntTransport(),
            credentialsPreviouslyValidated: settings.dataUsageSummary.lastSuccessfulSyncAt != nil
        )
        do {
            let traffic = try await provider.pollTraffic(now: Date())
            guard let download = traffic.cumulativeDownloadBytes,
                  let upload = traffic.cumulativeUploadBytes else {
                await provider.logout()
                return .failed
            }
            let sampledAt = Date()
            settings.recordTrafficCounters(
                download: download,
                upload: upload,
                source: traffic.cumulativeCounterSource,
                interface: traffic.cumulativeCounterInterface,
                for: profile.id,
                at: sampledAt
            )
            settings.recordSuccessfulSync(for: profile.id, at: sampledAt)
            RouterSnapshotCache.updateUsage(
                summary: settings.dataUsageSummary,
                routerProfileID: profile.id.uuidString,
                routerHost: profile.host,
                at: sampledAt
            )
            let summary = settings.dataUsageSummary
            let todaySum = summary.todayDownloadBytes.addingReportingOverflow(summary.todayUploadBytes)
            let todayTotal = todaySum.overflow ? UInt64.max : todaySum.partialValue
            await provider.logout()
            return .synced(todayTotalBytes: todayTotal)
        } catch {
            await provider.logout()
            return .failed
        }
    }
}

private final class BackgroundTaskCompletion: @unchecked Sendable {
    private let lock = NSLock()
    private var isCompleted = false
    private let task: BGTask

    init(task: BGTask) {
        self.task = task
    }

    func finish(success: Bool) {
        lock.lock()
        guard !isCompleted else {
            lock.unlock()
            return
        }
        isCompleted = true
        lock.unlock()
        task.setTaskCompleted(success: success)
    }
}
