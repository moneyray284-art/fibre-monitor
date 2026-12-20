import Foundation
#if canImport(WidgetKit)
import WidgetKit
#endif

@MainActor
public enum RouterSnapshotCache {
    public static var appGroupID: String { AppGroupResolver.resolve() }
    private static let snapshotKey = "linkwave.router.snapshot.v1"

    public static func save(
        rxPowerDbm: Double?, routerHost: String?, routerProfileID: String? = nil, routerModel: String? = nil,
        routerName: String? = nil, summary: DataUsageSummary, onlineClientCount: Int? = nil,
        offlineClientCount: Int? = nil, pppoeUptimeSeconds: Int?, at date: Date
    ) {
        let total = summary.todayDownloadBytes.addingReportingOverflow(summary.todayUploadBytes)
        let month = summary.monthDownloadBytes.addingReportingOverflow(summary.monthUploadBytes)
        let previous = read()
        let matches: Bool
        if let routerProfileID, let previousID = previous?.routerProfileID { matches = routerProfileID == previousID }
        else { matches = previous?.routerHost?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == routerHost?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        let monthTotal = month.overflow ? UInt64.max : month.partialValue
        persist(RouterSnapshot(
            routerProfileID: routerProfileID, routerHost: routerHost,
            routerModel: routerModel ?? (matches ? previous?.routerModel : nil),
            routerName: routerName ?? (matches ? previous?.routerName : nil), rxPowerDbm: rxPowerDbm,
            todayDownloadBytes: summary.todayDownloadBytes, todayUploadBytes: summary.todayUploadBytes,
            todayTotalBytes: total.overflow ? UInt64.max : total.partialValue,
            monthDownloadBytes: summary.monthDownloadBytes, monthUploadBytes: summary.monthUploadBytes,
            monthTotalBytes: monthTotal,
            dailyAverageBytes: dailyAverage(for: summary, monthTotal: monthTotal, at: date),
            onlineClientCount: onlineClientCount ?? (matches ? previous?.onlineClientCount : nil) ?? 0,
            offlineClientCount: offlineClientCount ?? (matches ? previous?.offlineClientCount : nil),
            pppoeUptimeSeconds: pppoeUptimeSeconds, updatedAt: date
        ))
    }

    public static func updateUsage(
        summary: DataUsageSummary,
        routerProfileID: String? = nil,
        routerHost: String? = nil,
        at date: Date
    ) {
        guard var snapshot = read() else { return }
        if let routerProfileID, let existingID = snapshot.routerProfileID, existingID != routerProfileID {
            return
        }
        if (routerProfileID == nil || snapshot.routerProfileID == nil),
           let routerHost,
           let existingHost = snapshot.routerHost,
           existingHost.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            != routerHost.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
            return
        }
        let today = summary.todayDownloadBytes.addingReportingOverflow(summary.todayUploadBytes)
        let month = summary.monthDownloadBytes.addingReportingOverflow(summary.monthUploadBytes)
        snapshot.todayDownloadBytes = summary.todayDownloadBytes
        snapshot.todayUploadBytes = summary.todayUploadBytes
        snapshot.todayTotalBytes = today.overflow ? UInt64.max : today.partialValue
        snapshot.monthDownloadBytes = summary.monthDownloadBytes
        snapshot.monthUploadBytes = summary.monthUploadBytes
        snapshot.monthTotalBytes = month.overflow ? UInt64.max : month.partialValue
        snapshot.dailyAverageBytes = dailyAverage(for: summary, monthTotal: snapshot.monthTotalBytes, at: date)
        snapshot.updatedAt = date
        persist(snapshot)
    }

    public static func updateRouterName(_ routerName: String?, forProfileID profileID: String) {
        guard var snapshot = read(), snapshot.routerProfileID == profileID else { return }
        snapshot.routerName = routerName
        persist(snapshot)
    }

    public static func clear(ifMatchingProfileID profileID: String) {
        guard let snapshot = read(), snapshot.routerProfileID == profileID else { return }
        UserDefaults.standard.removeObject(forKey: snapshotKey)
        let group = AppGroupResolver.resolve()
        UserDefaults(suiteName: group)?.removeObject(forKey: snapshotKey)
        if let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) {
            try? FileManager.default.removeItem(at: container.appendingPathComponent("router-snapshot.json"))
        }
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }

    static func dailyAverage(for summary: DataUsageSummary, monthTotal: UInt64, at date: Date) -> UInt64? {
        guard monthTotal > 0 else { return nil }
        let calendar = Calendar.current
        let trackedMonthDays = summary.historicalDailyHistory.filter {
            calendar.isDate($0.date, equalTo: date, toGranularity: .month) && ($0.totalBytes ?? 0) > 0
        }.count
        let divisor = trackedMonthDays > 0 ? trackedMonthDays : max(1, calendar.component(.day, from: date))
        return monthTotal / UInt64(divisor)
    }

    public static func load() -> RouterSnapshot? { read() }

    private static func read() -> RouterSnapshot? {
        let group = AppGroupResolver.resolve()
        if let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group),
           let data = try? Data(contentsOf: container.appendingPathComponent("router-snapshot.json")),
           let snapshot = try? JSONDecoder().decode(RouterSnapshot.self, from: data) { return snapshot }
        for store in [UserDefaults(suiteName: group), UserDefaults.standard] {
            guard let data = store?.data(forKey: snapshotKey),
                  let snapshot = try? JSONDecoder().decode(RouterSnapshot.self, from: data) else { continue }
            return snapshot
        }
        return nil
    }

    private static func persist(_ snapshot: RouterSnapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        UserDefaults.standard.set(data, forKey: snapshotKey)
        let group = AppGroupResolver.resolve()
        UserDefaults(suiteName: group)?.set(data, forKey: snapshotKey)
        if let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) {
            try? data.write(to: container.appendingPathComponent("router-snapshot.json"), options: .atomic)
        }
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }
}
