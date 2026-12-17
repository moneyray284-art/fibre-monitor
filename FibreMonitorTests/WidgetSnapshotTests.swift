import XCTest
@testable import FibreMonitor

final class WidgetSnapshotTests: XCTestCase {
    func testNewSnapshotFieldsEncodeAndDecode() throws {
        let snapshot = RouterSnapshot(routerName: "Home", monthDownloadBytes: 100, monthUploadBytes: 20,
                                      monthTotalBytes: 120, dailyAverageBytes: 6)
        let data = try JSONEncoder().encode(snapshot)
        let decoded = try JSONDecoder().decode(RouterSnapshot.self, from: data)
        XCTAssertEqual(decoded.routerName, "Home")
        XCTAssertEqual(decoded.monthDownloadBytes, 100)
        XCTAssertEqual(decoded.monthUploadBytes, 20)
        XCTAssertEqual(decoded.monthTotalBytes, 120)
        XCTAssertEqual(decoded.dailyAverageBytes, 6)
    }

    func testOldSnapshotDefaultsAddedFields() throws {
        let data = Data(#"{"todayDownloadBytes":4,"todayUploadBytes":5,"todayTotalBytes":9,"onlineClientCount":1,"updatedAt":0}"#.utf8)
        let decoded = try JSONDecoder().decode(RouterSnapshot.self, from: data)
        XCTAssertNil(decoded.routerName)
        XCTAssertEqual(decoded.monthDownloadBytes, 0)
        XCTAssertEqual(decoded.monthUploadBytes, 0)
        XCTAssertEqual(decoded.monthTotalBytes, 0)
        XCTAssertNil(decoded.dailyAverageBytes)
    }

    @MainActor
    func testLiveActivityPreferenceDefaultsOffAndPersists() throws {
        let suite = "dev.mattdev0.fibremonitor.widgettests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = SettingsStore(defaults: defaults, passwordStore: InMemoryPasswordStore())
        XCTAssertFalse(settings.liveActivityEnabled)
        settings.liveActivityEnabled = true
        XCTAssertTrue(SettingsStore(defaults: defaults, passwordStore: InMemoryPasswordStore()).liveActivityEnabled)
    }

    @MainActor
    func testDailyAverageUsesTrackedMonthDays() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone.current
        let day10 = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 12)))
        let day9 = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 9, hour: 12)))
        let summary = DataUsageSummary(
            todayDownloadBytes: 200,
            todayUploadBytes: 100,
            monthDownloadBytes: 500,
            monthUploadBytes: 100,
            historicalDailyHistory: [
                DailyUsagePoint(date: day9, label: "9", downloadBytes: 300, uploadBytes: 0),
                DailyUsagePoint(date: day10, label: "10", downloadBytes: 200, uploadBytes: 100)
            ]
        )
        XCTAssertEqual(RouterSnapshotCache.dailyAverage(for: summary, monthTotal: 600, at: day10), 300)
        XCTAssertNil(RouterSnapshotCache.dailyAverage(for: DataUsageSummary(), monthTotal: 0, at: day10))
    }

    @MainActor
    func testUpdateUsageGuardsMismatchedProfileAndClearRemovesMatchingSnapshot() {
        let profileA = UUID().uuidString
        let profileB = UUID().uuidString
        defer {
            RouterSnapshotCache.clear(ifMatchingProfileID: profileA)
            RouterSnapshotCache.clear(ifMatchingProfileID: profileB)
        }

        let initialSummary = DataUsageSummary(todayDownloadBytes: 100, todayUploadBytes: 50)
        RouterSnapshotCache.save(
            rxPowerDbm: -19.5,
            routerHost: "192.168.100.1",
            routerProfileID: profileA,
            routerModel: "HG8145X6",
            routerName: "Home Fibre",
            summary: initialSummary,
            onlineClientCount: 5,
            offlineClientCount: 2,
            pppoeUptimeSeconds: 3600,
            at: Date()
        )

        // Updating with a different profile ID must not overwrite profile A's snapshot.
        let otherSummary = DataUsageSummary(todayDownloadBytes: 999, todayUploadBytes: 888)
        RouterSnapshotCache.updateUsage(summary: otherSummary, routerProfileID: profileB, at: Date())
        XCTAssertEqual(RouterSnapshotCache.load()?.todayDownloadBytes, 100)
        XCTAssertEqual(RouterSnapshotCache.load()?.routerName, "Home Fibre")

        // Updating with the matching profile ID updates usage while preserving router metadata.
        RouterSnapshotCache.updateUsage(summary: otherSummary, routerProfileID: profileA, at: Date())
        XCTAssertEqual(RouterSnapshotCache.load()?.todayDownloadBytes, 999)
        XCTAssertEqual(RouterSnapshotCache.load()?.routerName, "Home Fibre")

        // Clearing with a non-matching ID leaves the snapshot intact; matching ID clears it.
        RouterSnapshotCache.clear(ifMatchingProfileID: profileB)
        XCTAssertNotNil(RouterSnapshotCache.load())
        RouterSnapshotCache.clear(ifMatchingProfileID: profileA)
        XCTAssertNil(RouterSnapshotCache.load())
    }

    @MainActor
    func testResetUsageZeroesSnapshotMetricsWhilePreservingRouterMetadataAndGuardingLegacyHost() {
        let profileID = UUID().uuidString
        defer {
            RouterSnapshotCache.save(
                rxPowerDbm: nil,
                routerHost: nil,
                routerProfileID: profileID,
                summary: DataUsageSummary(),
                pppoeUptimeSeconds: nil,
                at: Date()
            )
            RouterSnapshotCache.clear(ifMatchingProfileID: profileID)
        }

        let initialSummary = DataUsageSummary(
            todayDownloadBytes: 400,
            todayUploadBytes: 200,
            monthDownloadBytes: 1_200,
            monthUploadBytes: 600
        )
        RouterSnapshotCache.save(
            rxPowerDbm: -18.4,
            routerHost: "192.168.100.1",
            routerProfileID: profileID,
            routerModel: "HG8145X6",
            routerName: "Home Fibre",
            summary: initialSummary,
            onlineClientCount: 7,
            offlineClientCount: 1,
            pppoeUptimeSeconds: 7200,
            at: Date()
        )

        RouterSnapshotCache.updateUsage(
            summary: DataUsageSummary(),
            routerProfileID: profileID,
            routerHost: "192.168.100.1",
            at: Date()
        )

        let updated = RouterSnapshotCache.load()
        XCTAssertEqual(updated?.todayDownloadBytes, 0)
        XCTAssertEqual(updated?.todayUploadBytes, 0)
        XCTAssertEqual(updated?.todayTotalBytes, 0)
        XCTAssertEqual(updated?.monthDownloadBytes, 0)
        XCTAssertEqual(updated?.monthUploadBytes, 0)
        XCTAssertEqual(updated?.monthTotalBytes, 0)
        XCTAssertNil(updated?.dailyAverageBytes)
        XCTAssertEqual(updated?.routerName, "Home Fibre")
        XCTAssertEqual(updated?.rxPowerDbm, -18.4)
        XCTAssertEqual(updated?.onlineClientCount, 7)

        // Legacy snapshots without a profile ID must still verify routerHost before updating.
        RouterSnapshotCache.save(
            rxPowerDbm: -20.1,
            routerHost: "192.168.8.1",
            routerProfileID: nil,
            routerModel: "HG8145V5",
            routerName: "Legacy Router",
            summary: initialSummary,
            onlineClientCount: 3,
            offlineClientCount: 0,
            pppoeUptimeSeconds: 600,
            at: Date()
        )
        RouterSnapshotCache.updateUsage(
            summary: DataUsageSummary(),
            routerProfileID: profileID,
            routerHost: "192.168.100.1",
            at: Date()
        )
        let legacySnapshot = RouterSnapshotCache.load()
        XCTAssertEqual(legacySnapshot?.todayDownloadBytes, 400)
        XCTAssertEqual(legacySnapshot?.monthDownloadBytes, 1_200)
        XCTAssertEqual(legacySnapshot?.routerName, "Legacy Router")
    }
}
