import XCTest
@testable import FibreMonitor

final class UsageHistoryPartialTests: XCTestCase {
    private struct LegacyDay: Codable {
        var downloadBytes: UInt64
        var uploadBytes: UInt64
    }

    private struct LegacyProfileUsage: Codable {
        var lastDownloadCounter: UInt64?
        var lastUploadCounter: UInt64?
        var totalDownloadBytes: UInt64
        var totalUploadBytes: UInt64
        var days: [String: LegacyDay]
        var chartStartDayKey: String?
        var lastCounterSampleAt: Date?
        var lastSuccessfulSyncAt: Date?
        var observedDayKeys: [String]?
        var incompleteDayKeys: [String]?
        var partialTrackingVersion: Int?
        var lastConnectionObservationAt: Date?
        var connectionInterruptions: [ConnectionInterruption]?
    }

    @MainActor
    func testNormalOvernightSyncDoesNotMarkFinishedDayPartialAndTodayDoes() {
        let (defaults, suite, settings, profile) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite) }

        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let firstDay = calendar.date(byAdding: .day, value: -2, to: today)!
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today)!
        let firstMorning = calendar.date(bySettingHour: 8, minute: 0, second: 0, of: firstDay)!
        let firstEvening = calendar.date(bySettingHour: 16, minute: 0, second: 0, of: firstDay)!
        let yesterdayMorning = calendar.date(bySettingHour: 8, minute: 0, second: 0, of: yesterday)!
        let todaySample = Date()

        settings.recordTrafficCounters(download: 1_000, upload: 2_000, for: profile.id, at: firstMorning)
        settings.recordTrafficCounters(download: 1_500, upload: 2_500, for: profile.id, at: firstEvening)
        settings.recordTrafficCounters(download: 2_000, upload: 3_000, for: profile.id, at: yesterdayMorning)
        settings.recordTrafficCounters(download: 2_500, upload: 3_500, for: profile.id, at: todaySample)

        let history = settings.dataUsageSummary.historicalDailyHistory
        XCTAssertTrue(history.first(where: { calendar.isDate($0.date, inSameDayAs: firstDay) })?.isPartial == true)
        XCTAssertFalse(history.first(where: { calendar.isDate($0.date, inSameDayAs: yesterday) })?.isPartial ?? true)
        XCTAssertTrue(history.first(where: { calendar.isDate($0.date, inSameDayAs: today) })?.isPartial == true)
    }

    @MainActor
    func testLongGapAndCounterResetMarkAffectedDaysPartial() {
        let (defaults, suite, settings, profile) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite) }

        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let firstDay = calendar.date(byAdding: .day, value: -5, to: today)!
        let firstSample = calendar.date(bySettingHour: 8, minute: 0, second: 0, of: firstDay)!
        let afterLongGap = firstSample.addingTimeInterval(49 * 60 * 60)
        settings.recordTrafficCounters(download: 10_000_000_000, upload: 20_000_000_000, for: profile.id, at: firstSample)
        settings.recordTrafficCounters(download: 10_100_000_000, upload: 20_100_000_000, for: profile.id, at: afterLongGap)

        let longGapDay = Calendar.current.startOfDay(for: afterLongGap)
        XCTAssertTrue(settings.dataUsageSummary.historicalDailyHistory.first(where: {
            calendar.isDate($0.date, inSameDayAs: longGapDay)
        })?.isPartial == true)

        let followingDay = calendar.date(byAdding: .day, value: 1, to: longGapDay)!
        let resetSample = calendar.date(bySettingHour: 8, minute: 0, second: 0, of: followingDay)!
        settings.recordTrafficCounters(download: 10_200_000_000, upload: 20_200_000_000, for: profile.id, at: resetSample)
        let resetDay = calendar.date(byAdding: .day, value: 1, to: followingDay)!
        let resetTime = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: resetDay)!
        settings.recordTrafficCounters(download: 5_000, upload: 6_000, for: profile.id, at: resetTime)

        XCTAssertTrue(settings.dataUsageSummary.historicalDailyHistory.first(where: {
            calendar.isDate($0.date, inSameDayAs: resetDay)
        })?.isPartial == true)
    }

    @MainActor
    func testLegacyOvernightMarkersAreClearedExceptForFirstTrackingDay() throws {
        let (defaults, suite, settings, profile) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite) }

        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let dates = (-4 ... -2).compactMap { calendar.date(byAdding: .day, value: $0, to: today) }
        let keys = dates.map(dayKey)
        let days = Dictionary(uniqueKeysWithValues: keys.map { ($0, LegacyDay(downloadBytes: 1_000, uploadBytes: 500)) })
        let legacyUsage = LegacyProfileUsage(
            lastDownloadCounter: 10_000,
            lastUploadCounter: 20_000,
            totalDownloadBytes: 3_000,
            totalUploadBytes: 1_500,
            days: days,
            chartStartDayKey: keys[0],
            lastCounterSampleAt: dates.last,
            lastSuccessfulSyncAt: dates.last,
            observedDayKeys: keys,
            incompleteDayKeys: keys,
            partialTrackingVersion: nil,
            lastConnectionObservationAt: nil,
            connectionInterruptions: nil
        )
        defaults.set(try JSONEncoder().encode([profile.id.uuidString: legacyUsage]), forKey: "data_usage_v1")

        let upgraded = SettingsStore(defaults: defaults, passwordStore: InMemoryPasswordStore([profile.id.uuidString: "test-password"]))
        let history = upgraded.dataUsageSummary.historicalDailyHistory
        XCTAssertTrue(history.first(where: { calendar.isDate($0.date, inSameDayAs: dates[0]) })?.isPartial == true)
        XCTAssertFalse(history.first(where: { calendar.isDate($0.date, inSameDayAs: dates[1]) })?.isPartial ?? true)
        XCTAssertFalse(history.first(where: { calendar.isDate($0.date, inSameDayAs: dates[2]) })?.isPartial ?? true)
    }

    @MainActor
    func testVersionOneMarkersAreMigratedWithoutChangingRecordedUsage() throws {
        let (defaults, suite, settings, profile) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite) }

        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let dates = (-4 ... -2).compactMap { calendar.date(byAdding: .day, value: $0, to: today) }
        let keys = dates.map(dayKey)
        let days = Dictionary(uniqueKeysWithValues: keys.map { ($0, LegacyDay(downloadBytes: 1_000, uploadBytes: 500)) })
        let legacyUsage = LegacyProfileUsage(
            lastDownloadCounter: 10_000,
            lastUploadCounter: 20_000,
            totalDownloadBytes: 3_000,
            totalUploadBytes: 1_500,
            days: days,
            chartStartDayKey: keys[0],
            lastCounterSampleAt: dates.last,
            lastSuccessfulSyncAt: dates.last,
            observedDayKeys: keys,
            incompleteDayKeys: keys,
            partialTrackingVersion: 1,
            lastConnectionObservationAt: nil,
            connectionInterruptions: nil
        )
        defaults.set(try JSONEncoder().encode([profile.id.uuidString: legacyUsage]), forKey: "data_usage_v1")

        let upgraded = SettingsStore(defaults: defaults, passwordStore: InMemoryPasswordStore([profile.id.uuidString: "test-password"]))
        let history = upgraded.dataUsageSummary.historicalDailyHistory
        XCTAssertEqual(history.first(where: { calendar.isDate($0.date, inSameDayAs: dates[0]) })?.totalBytes, 1_500)
        XCTAssertTrue(history.first(where: { calendar.isDate($0.date, inSameDayAs: dates[0]) })?.isPartial == true)
        XCTAssertFalse(history.first(where: { calendar.isDate($0.date, inSameDayAs: dates[1]) })?.isPartial ?? true)
        XCTAssertFalse(history.first(where: { calendar.isDate($0.date, inSameDayAs: dates[2]) })?.isPartial ?? true)
    }

    @MainActor
    func testOnceDailyContinuousCountersCountFinishedDaysForForecast() {
        let (defaults, suite, settings, profile) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite) }

        let calendar = Calendar.current
        // Last month always has these days, while early in a month the current one doesn't.
        let thisMonth = calendar.dateInterval(of: .month, for: Date())!.start
        let firstDay = calendar.date(byAdding: .month, value: -1, to: thisMonth)!

        for offset in 0 ... 4 {
            let day = calendar.date(byAdding: .day, value: offset, to: firstDay)!
            let sample = calendar.date(bySettingHour: 8, minute: 0, second: 0, of: day)!
            let counter = UInt64(1_000 + offset * 1_000)
            settings.recordTrafficCounters(download: counter, upload: counter, for: profile.id, at: sample)
        }

        let history = settings.dataUsageSummary.historicalDailyHistory
        let finishedDays = (1 ... 4).compactMap { offset in
            calendar.date(byAdding: .day, value: offset, to: firstDay)
        }
        XCTAssertTrue(finishedDays.allSatisfy { day in
            history.first(where: { calendar.isDate($0.date, inSameDayAs: day) })?.isPartial == false
        })

        let forecast = NetworkInsightsAnalyzer.forecast(
            history: history,
            selectedMonth: firstDay,
            todayDownloadBytes: 0,
            todayUploadBytes: 0,
            now: Date(),
            calendar: calendar
        )
        XCTAssertEqual(forecast.completedDayCount, 4)
    }

    @MainActor
    func testExactly48HourGapDoesNotMarkFinishedDayPartial() {
        let (defaults, suite, settings, profile) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite) }

        let calendar = Calendar.current
        let firstDay = calendar.date(byAdding: .day, value: -8, to: calendar.startOfDay(for: Date()))!
        let firstSample = calendar.date(bySettingHour: 8, minute: 0, second: 0, of: firstDay)!
        let secondSample = firstSample.addingTimeInterval(48 * 60 * 60)
        settings.recordTrafficCounters(download: 1_000, upload: 1_000, for: profile.id, at: firstSample)
        settings.recordTrafficCounters(download: 2_000, upload: 2_000, for: profile.id, at: secondSample)

        let secondDay = calendar.startOfDay(for: secondSample)
        XCTAssertFalse(settings.dataUsageSummary.historicalDailyHistory.first(where: {
            calendar.isDate($0.date, inSameDayAs: secondDay)
        })?.isPartial ?? true)
    }

    func testLocalDayKeysRoundTripWithoutWeekdayOrDateDrift() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Australia/Sydney"))
        let keys = ["2026-11-24", "2026-11-25", "2026-11-26"]
        let dates = try keys.map { key in
            try XCTUnwrap(UsageCalendarDay.date(from: key, calendar: calendar))
        }

        XCTAssertEqual(dates.map { UsageCalendarDay.key(for: $0, calendar: calendar) }, keys)
        XCTAssertEqual(dates.map { UsageCalendarDay.dayNumber(for: $0, calendar: calendar) }, [24, 25, 26])
        XCTAssertEqual(dates.map { calendar.component(.weekday, from: $0) }, [3, 4, 5])
        XCTAssertNil(UsageCalendarDay.date(from: "2026-11-31", calendar: calendar))
    }

    func testDailyChartUsesUniqueLocalCalendarDatesAndLabels() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Australia/Sydney"))
        let selectedMonth = try XCTUnwrap(UsageCalendarDay.date(from: "2026-11-01", calendar: calendar))
        let now = try XCTUnwrap(UsageCalendarDay.date(from: "2026-11-30", calendar: calendar))
        let history = try ["2026-11-24", "2026-11-25", "2026-11-26"].map { key -> DailyUsagePoint in
            let date = try XCTUnwrap(UsageCalendarDay.date(from: key, calendar: calendar))
            return DailyUsagePoint(date: date, label: "", downloadBytes: 1_000, uploadBytes: 0)
        }

        let chart = DailyUsageChartData.make(
            history: history,
            todayDownloadBytes: 0,
            todayUploadBytes: 0,
            selectedMonth: selectedMonth,
            now: now,
            calendar: calendar
        )

        let actualKeys = chart.monthPoints.map { UsageCalendarDay.key(for: $0.date, calendar: calendar) }
        XCTAssertEqual(actualKeys.count, 30)
        XCTAssertEqual(Set(actualKeys).count, 30)
        XCTAssertEqual(actualKeys.first, "2026-11-01")
        XCTAssertEqual(actualKeys.last, "2026-11-30")
        XCTAssertEqual(chart.monthPoints.map(\.label), (1 ... 30).map { String($0) })
        let selectedDates = chart.monthPoints.filter { [24, 25, 26].contains(UsageCalendarDay.dayNumber(for: $0.date, calendar: calendar)) }
        XCTAssertEqual(selectedDates.map { calendar.component(.weekday, from: $0.date) }, [3, 4, 5])
        XCTAssertTrue(selectedDates.allSatisfy { $0.totalBytes == 1_000 })
    }

    @MainActor
    func testMigratingFromLegacy32BitTo64BitGponRebaselinesWithoutFakeSpikeAndTracksLargeMovie() {
        let (defaults, suite, settings, profile) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite) }

        let now = noonToday
        // Legacy 32-bit baseline + 500 MB downloaded today.
        settings.recordTrafficCounters(download: 3_400_000_000, upload: 1_000_000_000, for: profile.id, at: now.addingTimeInterval(-3600))
        settings.recordTrafficCounters(download: 3_900_000_000, upload: 1_050_000_000, for: profile.id, at: now)
        XCTAssertEqual(settings.dataUsageSummary.todayDownloadBytes, 500_000_000)
        XCTAssertEqual(settings.dataUsageSummary.todayUploadBytes, 50_000_000)

        // Upgrade to 64-bit GPON counter (218.7 GB cumulative): must re-baseline cleanly without spiking today.
        settings.recordTrafficCounters(
            download: 218_700_000_000,
            upload: 8_000_000_000,
            source: .gponOptic64,
            for: profile.id,
            at: now
        )
        XCTAssertEqual(settings.dataUsageSummary.todayDownloadBytes, 500_000_000)
        XCTAssertEqual(settings.dataUsageSummary.todayUploadBytes, 50_000_000)

        // Watch a 10 GB movie without opening the app in between (> 2x 32-bit wrap).
        settings.recordTrafficCounters(
            download: 228_700_000_000,
            upload: 8_200_000_000,
            source: .gponOptic64,
            for: profile.id,
            at: now
        )
        XCTAssertEqual(settings.dataUsageSummary.todayDownloadBytes, 10_500_000_000)
        XCTAssertEqual(settings.dataUsageSummary.todayUploadBytes, 250_000_000)
    }

    @MainActor
    func test64BitCounterBackwardsMoveTreatsAsResetNot32BitWrap() {
        let (defaults, suite, settings, profile) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite) }

        let now = noonToday
        // Previous value happens to sit in the upper half of UInt32 (3.5 GB), then router reboots to 100 MB.
        settings.recordTrafficCounters(
            download: 3_500_000_000,
            upload: 500_000_000,
            source: .gponOptic64,
            for: profile.id,
            at: now.addingTimeInterval(-600)
        )
        settings.recordTrafficCounters(
            download: 100_000_000,
            upload: 10_000_000,
            source: .gponOptic64,
            for: profile.id,
            at: now
        )
        // Must count only the 100 MB after reboot, not add a bogus 32-bit wrap (~894 MB).
        XCTAssertEqual(settings.dataUsageSummary.todayDownloadBytes, 100_000_000)
        XCTAssertEqual(settings.dataUsageSummary.todayUploadBytes, 10_000_000)
    }

    @MainActor
    func testWan32ReconnectIsNotCountedAsA32BitWrap() {
        let (defaults, suite, settings, profile) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite) }

        let now = noonToday
        settings.recordTrafficCounters(
            download: 3_000_000_000,
            upload: 2_600_000_000,
            source: .wan32,
            for: profile.id,
            at: now.addingTimeInterval(-600)
        )
        settings.recordTrafficCounters(download: 50_000, upload: 20_000, source: .wan32, for: profile.id, at: now)
        // Only the bytes since the reconnect, not the ~1.3 GB and ~1.7 GB that two wraps would mean.
        XCTAssertEqual(settings.dataUsageSummary.todayDownloadBytes, 50_000)
        XCTAssertEqual(settings.dataUsageSummary.todayUploadBytes, 20_000)
    }

    @MainActor
    func testWan32SingleWrapIsStillCounted() {
        let (defaults, suite, settings, profile) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite) }

        let now = noonToday
        settings.recordTrafficCounters(
            download: 4_294_000_000,
            upload: 1_000_000,
            source: .wan32,
            for: profile.id,
            at: now.addingTimeInterval(-600)
        )
        settings.recordTrafficCounters(download: 1_032_704, upload: 2_000_000, source: .wan32, for: profile.id, at: now)
        XCTAssertEqual(settings.dataUsageSummary.todayDownloadBytes, 2_000_000)
        XCTAssertEqual(settings.dataUsageSummary.todayUploadBytes, 1_000_000)
    }

    @MainActor
    func testTransientWan32ReadingNeverOverwrites64BitBaseline() {
        let (defaults, suite, settings, profile) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite) }

        let now = noonToday
        settings.recordTrafficCounters(
            download: 200_000_000_000,
            upload: 5_000_000_000,
            source: .gponOptic64,
            for: profile.id,
            at: now.addingTimeInterval(-3600)
        )
        // A stray 32-bit reading must be ignored rather than re-baselining and dropping the gap.
        settings.recordTrafficCounters(
            download: 1_200_000_000,
            upload: 300_000_000,
            source: .wan32,
            for: profile.id,
            at: now.addingTimeInterval(-1800)
        )
        settings.recordTrafficCounters(
            download: 215_000_000_000,
            upload: 5_500_000_000,
            source: .gponOptic64,
            for: profile.id,
            at: now
        )
        XCTAssertEqual(settings.dataUsageSummary.todayDownloadBytes, 15_000_000_000)
        XCTAssertEqual(settings.dataUsageSummary.todayUploadBytes, 500_000_000)
    }

    @MainActor
    func testChangingProfileHostRebaselinesCountersWithoutFakeSpike() {
        let (defaults, suite, settings, profile) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite) }

        let now = noonToday
        settings.recordTrafficCounters(
            download: 10_000_000_000,
            upload: 1_000_000_000,
            source: .gponOptic64,
            for: profile.id,
            at: now.addingTimeInterval(-3600)
        )
        settings.recordTrafficCounters(
            download: 11_000_000_000,
            upload: 1_100_000_000,
            source: .gponOptic64,
            for: profile.id,
            at: now
        )
        XCTAssertEqual(settings.dataUsageSummary.todayDownloadBytes, 1_000_000_000)

        var updated = profile
        updated.host = "192.168.100.1"
        settings.updateProfile(updated)

        // First poll against the new router must re-baseline cleanly without adding 489 GB.
        settings.recordTrafficCounters(
            download: 500_000_000_000,
            upload: 20_000_000_000,
            source: .gponOptic64,
            for: profile.id,
            at: now
        )
        XCTAssertEqual(settings.dataUsageSummary.todayDownloadBytes, 1_000_000_000)

        // Subsequent poll on the new router counts normally (+2 GB).
        settings.recordTrafficCounters(
            download: 502_000_000_000,
            upload: 20_500_000_000,
            source: .gponOptic64,
            for: profile.id,
            at: now
        )
        XCTAssertEqual(settings.dataUsageSummary.todayDownloadBytes, 3_000_000_000)
        XCTAssertEqual(settings.dataUsageSummary.todayUploadBytes, 600_000_000)
    }

    @MainActor
    func testRestoreAndSharedHistoryMergeKeepSinceTrackingTotalsConsistent() {
        let suite = "dev.mattdev0.fibremonitor.usage-tests.\(UUID().uuidString)"
        let sharedSuite = "dev.mattdev0.fibremonitor.usage-shared.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        let sharedDefaults = UserDefaults(suiteName: sharedSuite)!
        defer {
            defaults.removePersistentDomain(forName: suite)
            sharedDefaults.removePersistentDomain(forName: sharedSuite)
        }

        let initial = SettingsStore(defaults: defaults, passwordStore: InMemoryPasswordStore(), sharedDefaults: sharedDefaults)
        let profile = initial.addProfile(RouterProfile.mtnTemplate(), password: "test-password")
        initial.restoreTodayUsageFromRouterSnapshot(downloadBytes: 4_000_000_000, uploadBytes: 500_000_000, for: profile.id)
        XCTAssertEqual(initial.dataUsageSummary.totalDownloadBytes, 4_000_000_000)
        XCTAssertEqual(initial.dataUsageSummary.totalUploadBytes, 500_000_000)

        // Simulate local data_usage_v1 being cleared while shared daily history remains intact.
        defaults.removeObject(forKey: "data_usage_v1")
        let restored = SettingsStore(defaults: defaults, passwordStore: InMemoryPasswordStore(), sharedDefaults: sharedDefaults)
        XCTAssertEqual(restored.dataUsageSummary.todayDownloadBytes, 4_000_000_000)
        XCTAssertEqual(restored.dataUsageSummary.totalDownloadBytes, 4_000_000_000)
        XCTAssertEqual(restored.dataUsageSummary.totalUploadBytes, 500_000_000)
    }

    @MainActor
    func testResetUsageStatisticsWithFreshBaselineContinuesTrackingOnlyPostResetBytesAndPreservesSyncState() throws {
        let suite = "dev.mattdev0.fibremonitor.usage-tests.\(UUID().uuidString)"
        let sharedSuite = "dev.mattdev0.fibremonitor.shared-usage-tests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let sharedDefaults = try XCTUnwrap(UserDefaults(suiteName: sharedSuite))
        defer {
            defaults.removePersistentDomain(forName: suite)
            sharedDefaults.removePersistentDomain(forName: sharedSuite)
        }

        let passwordStore = InMemoryPasswordStore()
        let settings = SettingsStore(defaults: defaults, passwordStore: passwordStore, sharedDefaults: sharedDefaults)
        let profile = settings.addProfile(RouterProfile.mtnTemplate(), password: "test-password")

        let calendar = Calendar.current
        let postResetSampleAt = noonToday
        let resetDate = postResetSampleAt.addingTimeInterval(-15)
        let today = calendar.startOfDay(for: postResetSampleAt)
        let yesterday = try XCTUnwrap(calendar.date(byAdding: .day, value: -1, to: today))
        let yesterdayMorning = try XCTUnwrap(calendar.date(bySettingHour: 9, minute: 0, second: 0, of: yesterday))
        let lastSampleAt = resetDate.addingTimeInterval(-10)

        settings.recordTrafficCounters(download: 1_000, upload: 500, for: profile.id, at: yesterdayMorning)
        settings.recordTrafficCounters(download: 5_000, upload: 2_500, for: profile.id, at: lastSampleAt)
        settings.recordSuccessfulSync(for: profile.id, at: lastSampleAt)
        settings.recordConnectionObservation(isReachable: false, for: profile.id, at: lastSampleAt)

        XCTAssertTrue(settings.hasActiveProfileStatistics)
        XCTAssertEqual(settings.connectionHistory.count, 1)

        settings.resetUsageStatistics(for: profile.id, at: resetDate)

        XCTAssertEqual(settings.dataUsageSummary.todayDownloadBytes, 0)
        XCTAssertEqual(settings.dataUsageSummary.todayUploadBytes, 0)
        XCTAssertEqual(settings.dataUsageSummary.monthDownloadBytes, 0)
        XCTAssertEqual(settings.dataUsageSummary.monthUploadBytes, 0)
        XCTAssertEqual(settings.dataUsageSummary.totalDownloadBytes, 0)
        XCTAssertEqual(settings.dataUsageSummary.totalUploadBytes, 0)
        XCTAssertTrue(settings.connectionHistory.isEmpty)
        XCTAssertFalse(settings.hasActiveProfileStatistics)
        XCTAssertNotNil(settings.dataUsageSummary.lastSuccessfulSyncAt)

        // Relaunching with the same defaults + shared App Group defaults must not resurrect cleared days.
        let relaunched = SettingsStore(defaults: defaults, passwordStore: passwordStore, sharedDefaults: sharedDefaults)
        XCTAssertEqual(relaunched.dataUsageSummary.todayDownloadBytes, 0)
        XCTAssertEqual(relaunched.dataUsageSummary.totalDownloadBytes, 0)
        XCTAssertFalse(relaunched.hasActiveProfileStatistics)

        relaunched.recordTrafficCounters(download: 5_600, upload: 2_800, for: profile.id, at: postResetSampleAt)

        XCTAssertEqual(relaunched.dataUsageSummary.todayDownloadBytes, 600)
        XCTAssertEqual(relaunched.dataUsageSummary.todayUploadBytes, 300)
        XCTAssertEqual(relaunched.dataUsageSummary.totalDownloadBytes, 600)
        XCTAssertEqual(relaunched.dataUsageSummary.totalUploadBytes, 300)
        let todayPoint = relaunched.dataUsageSummary.historicalDailyHistory.first {
            calendar.isDate($0.date, inSameDayAs: postResetSampleAt)
        }
        XCTAssertEqual(todayPoint?.isPartial, true)
    }

    @MainActor
    func testResetUsageStatisticsWithStaleBaselineReanchorsNextSampleAndIsolatesOtherProfiles() throws {
        let suite = "dev.mattdev0.fibremonitor.usage-tests.\(UUID().uuidString)"
        let sharedSuite = "dev.mattdev0.fibremonitor.shared-usage-tests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let sharedDefaults = try XCTUnwrap(UserDefaults(suiteName: sharedSuite))
        defer {
            defaults.removePersistentDomain(forName: suite)
            sharedDefaults.removePersistentDomain(forName: sharedSuite)
        }

        let settings = SettingsStore(defaults: defaults, passwordStore: InMemoryPasswordStore(), sharedDefaults: sharedDefaults)
        let profileA = settings.addProfile(RouterProfile.mtnTemplate(), password: "test-password-a")
        let profileB = settings.addProfile(RouterProfile.mtnTemplate(), password: "test-password-b", select: false)

        let secondPostResetAt = noonToday
        let firstPostResetAt = secondPostResetAt.addingTimeInterval(-10)
        let resetDate = firstPostResetAt.addingTimeInterval(-5 * 60)
        let staleSampleAt = resetDate.addingTimeInterval(-4 * 60 * 60)

        settings.recordTrafficCounters(download: 1_000, upload: 500, for: profileA.id, at: staleSampleAt.addingTimeInterval(-60))
        settings.recordTrafficCounters(download: 5_000, upload: 2_500, for: profileA.id, at: staleSampleAt)
        settings.recordTrafficCounters(download: 1_000, upload: 500, for: profileB.id, at: staleSampleAt.addingTimeInterval(-60))
        settings.recordTrafficCounters(download: 9_000, upload: 4_000, for: profileB.id, at: staleSampleAt)

        settings.resetUsageStatistics(for: profileA.id, at: resetDate)

        XCTAssertFalse(settings.hasStatistics(for: profileA.id))
        XCTAssertTrue(settings.hasStatistics(for: profileB.id))

        settings.recordTrafficCounters(download: 50_000_000, upload: 25_000_000, for: profileA.id, at: firstPostResetAt)
        XCTAssertEqual(settings.dataUsageSummary.todayDownloadBytes, 0)
        XCTAssertEqual(settings.dataUsageSummary.totalDownloadBytes, 0)

        settings.recordTrafficCounters(download: 50_001_000, upload: 25_000_400, for: profileA.id, at: secondPostResetAt)
        XCTAssertEqual(settings.dataUsageSummary.todayDownloadBytes, 1_000)
        XCTAssertEqual(settings.dataUsageSummary.todayUploadBytes, 400)
        XCTAssertEqual(settings.dataUsageSummary.totalDownloadBytes, 1_000)
        XCTAssertEqual(settings.dataUsageSummary.totalUploadBytes, 400)
    }

    // MARK: Usage between two readings

    @MainActor
    func testOvernightUsageIsSharedBetweenBothDays() {
        let (defaults, suite, settings, profile) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite) }

        record(100_000_000_000, in: settings, for: profile, at: june(9, 20))
        record(100_000_000_000, in: settings, for: profile, at: june(10, 0))
        record(110_000_000_000, in: settings, for: profile, at: june(10, 21))
        // Three of these eleven hours are before midnight.
        record(121_000_000_000, in: settings, for: profile, at: june(11, 8))

        let firstDay = usage(on: june(10, 12), in: settings)
        XCTAssertEqual(firstDay?.downloadBytes, 13_000_000_000)
        XCTAssertEqual(firstDay?.uploadBytes, 1_300_000_000)
        XCTAssertEqual(firstDay?.isPartial, false)
        XCTAssertEqual(usage(on: june(11, 12), in: settings)?.downloadBytes, 8_000_000_000)
        XCTAssertEqual(settings.dataUsageSummary.totalDownloadBytes, 21_000_000_000)
    }

    @MainActor
    func testADayWithoutAReadingGetsItsShareAndIsPartial() {
        let (defaults, suite, settings, profile) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite) }

        record(100_000_000_000, in: settings, for: profile, at: june(9, 20))
        record(100_000_000_000, in: settings, for: profile, at: june(10, 20))
        record(136_000_000_000, in: settings, for: profile, at: june(12, 8))

        let days = [10, 11, 12].map { usage(on: june($0, 12), in: settings) }
        XCTAssertEqual(days.map { $0?.downloadBytes }, [4_000_000_000, 24_000_000_000, 8_000_000_000])
        XCTAssertEqual(days.map { $0?.isPartial }, [false, true, false])
    }

    func testDaySharesFollowTheLengthOfEachDayAndAddUp() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Australia/Sydney"))
        func noon(_ month: Int, _ day: Int) throws -> Date {
            try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: 12)))
        }

        // In Sydney, April 5 has 25 hours and October 4 has 23.
        let autumn = try UsageCalendarDay.split(49_000, from: noon(4, 4), to: noon(4, 6), calendar: calendar)
        XCTAssertEqual(autumn.map { $0.key }, ["2026-04-04", "2026-04-05", "2026-04-06"])
        XCTAssertEqual(autumn.map { $0.bytes }, [12_000, 25_000, 12_000])
        let spring = try UsageCalendarDay.split(47_000, from: noon(10, 3), to: noon(10, 5), calendar: calendar)
        XCTAssertEqual(spring.map { $0.key }, ["2026-10-03", "2026-10-04", "2026-10-05"])
        XCTAssertEqual(spring.map { $0.bytes }, [12_000, 23_000, 12_000])

        let uneven = try UsageCalendarDay.split(1_000_003, from: noon(6, 1), to: noon(6, 8), calendar: calendar)
        XCTAssertEqual(uneven.count, 8)
        XCTAssertEqual(uneven.reduce(0) { $0 + $1.bytes }, 1_000_003)

        // Only a wrong clock goes back, or skips more than a year.
        let afterClockChange = try UsageCalendarDay.split(500, from: noon(6, 8), to: noon(6, 1), calendar: calendar)
        XCTAssertEqual(afterClockChange.map { $0.key }, ["2026-06-01"])
        XCTAssertEqual(afterClockChange.map { $0.bytes }, [500])
        let distant = try UsageCalendarDay.split(500, from: .distantPast, to: noon(6, 1), calendar: calendar)
        XCTAssertEqual(distant.map { $0.bytes }, [500])
    }

    // MARK: Readings that aren't usage

    @MainActor
    func testLateAndSlightlyLowerReadingsAddNothing() {
        let (defaults, suite, settings, profile) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite) }

        let start = june(10, 12)
        record(300_000_000_000, in: settings, for: profile, at: start)
        record(300_010_000_000, in: settings, for: profile, at: start.addingTimeInterval(10))
        // Taken before the last reading, and dated before or after it.
        record(300_005_000_000, in: settings, for: profile, at: start.addingTimeInterval(9))
        record(300_005_000_000, in: settings, for: profile, at: start.addingTimeInterval(11))
        XCTAssertEqual(settings.dataUsageSummary.totalDownloadBytes, 10_000_000)

        record(300_020_000_000, in: settings, for: profile, at: start.addingTimeInterval(20))
        XCTAssertEqual(settings.dataUsageSummary.totalDownloadBytes, 20_000_000)
        XCTAssertEqual(settings.dataUsageSummary.totalUploadBytes, 2_000_000)

        // Soon after a restart the counters are small, so a late reading is far lower than the last one.
        record(20_000_000, in: settings, for: profile, at: start.addingTimeInterval(3_600))
        record(30_000_000, in: settings, for: profile, at: start.addingTimeInterval(3_610))
        record(22_000_000, in: settings, for: profile, at: start.addingTimeInterval(3_609))
        XCTAssertEqual(settings.dataUsageSummary.totalDownloadBytes, 50_000_000)
    }

    @MainActor
    func testAnImpossibleJumpStartsANewBaseline() {
        let (defaults, suite, settings, profile) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite) }

        record(500_000_000_000, in: settings, for: profile, at: june(9, 12))
        let start = june(10, 12)
        record(500_000_000_000, in: settings, for: profile, at: start)
        XCTAssertEqual(usage(on: start, in: settings)?.isPartial, false)
        // Another router at the same address, and back. No line carries that much in a second.
        record(120_000_000_000, in: settings, for: profile, at: start.addingTimeInterval(1))
        record(500_000_000_000, in: settings, for: profile, at: start.addingTimeInterval(2))
        XCTAssertEqual(settings.dataUsageSummary.totalDownloadBytes, 0)
        XCTAssertEqual(usage(on: start, in: settings)?.isPartial, true)

        record(501_000_000_000, in: settings, for: profile, at: start.addingTimeInterval(60))
        XCTAssertEqual(settings.dataUsageSummary.totalDownloadBytes, 1_000_000_000)
    }

    @MainActor
    func testRecordingContinuesAfterTheClockIsSetBack() {
        let (defaults, suite, settings, profile) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite) }

        record(100_000_000_000, in: settings, for: profile, at: june(12, 12))
        record(101_000_000_000, in: settings, for: profile, at: june(10, 9))
        record(103_000_000_000, in: settings, for: profile, at: june(10, 10))
        XCTAssertEqual(usage(on: june(10, 12), in: settings)?.downloadBytes, 3_000_000_000)
        XCTAssertEqual(settings.dataUsageSummary.totalDownloadBytes, 3_000_000_000)

        // A lower counter can't be checked against the time that passed, so usage counts from there.
        record(60_000_000_000, in: settings, for: profile, at: june(9, 8))
        record(61_000_000_000, in: settings, for: profile, at: june(9, 9))
        XCTAssertEqual(settings.dataUsageSummary.totalDownloadBytes, 4_000_000_000)
    }

    // MARK: Changing counters

    @MainActor
    func testRecordingContinuesWhenTheRouterOnlyHas32BitCountersLeft() {
        let (defaults, suite, settings, profile) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite) }

        record(200_000_000_000, in: settings, for: profile, at: june(9, 8))
        record(201_000_000_000, in: settings, for: profile, at: june(9, 18))
        record(500_000_000, source: .wan32, in: settings, for: profile, at: june(9, 20))
        record(1_500_000_000, source: .wan32, in: settings, for: profile, at: june(10, 8))
        record(2_500_000_000, source: .wan32, in: settings, for: profile, at: june(10, 18))

        XCTAssertEqual(settings.dataUsageSummary.totalDownloadBytes, 3_000_000_000)
        XCTAssertEqual(settings.lastTrafficSampleDate(for: profile.id), june(10, 18))
    }

    @MainActor
    func testAReturning64BitCounterAddsOnlyWhatTheOthersMissed() {
        let (defaults, suite, settings, profile) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite) }

        record(200_000_000_000, in: settings, for: profile, at: june(9, 12))
        record(200_000_000_000, in: settings, for: profile, at: june(10, 8))
        record(1_000_000_000, source: .wan32, in: settings, for: profile, at: june(10, 9))
        record(1_500_000_000, source: .wan32, in: settings, for: profile, at: june(10, 10))
        XCTAssertEqual(settings.dataUsageSummary.totalDownloadBytes, 500_000_000)
        XCTAssertEqual(usage(on: june(10, 12), in: settings)?.isPartial, true)

        let relaunched = SettingsStore(defaults: defaults, passwordStore: InMemoryPasswordStore())
        record(203_000_000_000, in: relaunched, for: profile, at: june(10, 11))
        XCTAssertEqual(relaunched.dataUsageSummary.totalDownloadBytes, 3_000_000_000)
        XCTAssertEqual(relaunched.dataUsageSummary.totalUploadBytes, 300_000_000)
        XCTAssertEqual(usage(on: june(10, 12), in: relaunched)?.downloadBytes, 3_000_000_000)
        XCTAssertEqual(usage(on: june(10, 12), in: relaunched)?.isPartial, false)
    }

    @MainActor
    func testUsageOfAnotherConnectionIsNotTakenOffAReturningOne() {
        let (defaults, suite, settings, profile) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite) }

        let internet = "InternetGatewayDevice.WANDevice.1.WANConnectionDevice.2.WANPPPConnection.1"
        record(1_000_000_000, source: .wan32, interface: internet, in: settings, for: profile, at: june(10, 8))
        record(1_100_000_000, source: .wan32, interface: internet, in: settings, for: profile, at: june(10, 9))
        record(200_000_000, source: .wan32, in: settings, for: profile, at: june(10, 10))
        record(700_000_000, source: .wan32, in: settings, for: profile, at: june(10, 11))
        record(1_400_000_000, source: .wan32, interface: internet, in: settings, for: profile, at: june(10, 12))

        XCTAssertEqual(settings.dataUsageSummary.totalDownloadBytes, 900_000_000)
    }

    @MainActor
    func testA32BitCounterThatCouldHaveWrappedUnseenMarksTheDayPartial() {
        let (defaults, suite, settings, profile) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite) }

        // Readings up to 12 hours apart, then 13 hours.
        let samples = [june(9, 8), june(9, 20), june(10, 7), june(10, 19), june(11, 6), june(11, 19)]
        for (index, date) in samples.enumerated() {
            record(1_000_000_000 + UInt64(index) * 100_000_000, source: .wan32, in: settings, for: profile, at: date)
        }

        XCTAssertEqual(usage(on: june(10, 12), in: settings)?.isPartial, false)
        XCTAssertEqual(usage(on: june(11, 12), in: settings)?.isPartial, true)
    }

    // MARK: Helpers

    /// Records a reading with a tenth of the download as upload, so both counters move together as on a router.
    @MainActor
    private func record(
        _ download: UInt64,
        source: TrafficCounterSource = .gponOptic64,
        interface: String? = nil,
        in settings: SettingsStore,
        for profile: RouterProfile,
        at date: Date
    ) {
        settings.recordTrafficCounters(
            download: download, upload: download / 10, source: source, interface: interface, for: profile.id, at: date
        )
    }

    @MainActor
    private func usage(on date: Date, in settings: SettingsStore) -> DailyUsagePoint? {
        settings.dataUsageSummary.historicalDailyHistory.first {
            Calendar.current.isDate($0.date, inSameDayAs: date)
        }
    }

    private func june(_ day: Int, _ hour: Int) -> Date {
        Calendar.current.date(from: DateComponents(year: 2026, month: 6, day: day, hour: hour))!
    }

    /// Samples taken up to some hours before noon still fall on today, whenever the test runs.
    private var noonToday: Date {
        Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: Date())!
    }

    @MainActor
    private func makeStore() -> (UserDefaults, String, SettingsStore, RouterProfile) {
        let suite = "dev.mattdev0.fibremonitor.usage-tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        let settings = SettingsStore(defaults: defaults, passwordStore: InMemoryPasswordStore())
        let profile = settings.addProfile(RouterProfile.mtnTemplate(), password: "test-password")
        return (defaults, suite, settings, profile)
    }

    private func dayKey(_ date: Date) -> String {
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
}
