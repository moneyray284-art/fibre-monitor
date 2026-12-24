import XCTest
@testable import FibreMonitor

/// Logging out, backgrounding and changing address while router requests are still running.
final class RouterSessionLifecycleTests: XCTestCase {
    private let trafficPath = "/html/bbsp/common/get_wan_list_pppwanstat.asp"
    private let diagnosticPath = "/html/bbsp/maintenance/complex.cgi"

    // MARK: Login

    func testALateFailureDoesNotCancelTheLoginInProgress() async throws {
        let transport = HoldingTransport(holding: "/login.cgi")
        script(transport.router)
        let coordinator = RouterAuthCoordinator(
            credentials: .init(host: "192.168.100.1", username: "root", password: "secret"),
            transport: transport
        )

        let login = Task { try await coordinator.authenticate() }
        await waitUntil("the login is waiting for the router") { transport.heldCount == 1 }
        // A request from the previous session fails now and reads the generation the login started in.
        let pending = await coordinator.currentGeneration()
        let endedPendingLogin = await coordinator.invalidateSession(ifGeneration: pending)
        XCTAssertFalse(endedPendingLogin)
        transport.releaseNext()
        _ = try await login.value

        // The session it opened can still expire, and the next request then logs in again.
        let current = await coordinator.currentGeneration()
        let endedSession = await coordinator.invalidateSession(ifGeneration: current)
        XCTAssertTrue(endedSession)
        let nextLogin = Task { try await coordinator.authenticate() }
        await waitUntil("a new login is sent") { transport.heldCount == 1 }
        transport.releaseNext()
        _ = try await nextLogin.value
        XCTAssertEqual(loginCount(transport.router), 2)
    }

    // MARK: Logout

    @MainActor
    func testLogoutDuringASyncStaysLoggedOutUntilReconnect() async {
        let transport = HoldingTransport(holding: trafficPath)
        script(transport.router)
        let vm = MonitorViewModel(settings: makeSettings(), transport: transport)

        let sync = Task { await vm.refreshAll() }
        await waitUntil("the sync is waiting for the router") { transport.heldCount == 1 }
        await vm.logoutSession()
        transport.releaseNext()
        await sync.value

        XCTAssertTrue(vm.isLoggedOut)
        XCTAssertFalse(vm.isConnected)
        XCTAssertEqual(vm.connectionState, .offline)
        XCTAssertEqual(loginCount(transport.router), 1, "a cancelled sync must not log in again")

        vm.reconnectSession()
        await waitUntil("reconnecting starts a new sync") { transport.heldCount == 1 }
        transport.releaseNext()
        await waitUntil("the app is connected again") { vm.isConnected }
        XCTAssertFalse(vm.isLoggedOut)
    }

    @MainActor
    func testLogoutWaitsForALiveSpeedReading() async {
        let transport = HoldingTransport(holding: trafficPath)
        script(transport.router)
        let vm = MonitorViewModel(settings: makeSettings(), transport: transport)
        let sync = Task { await vm.refreshAll() }
        await waitUntil("the sync is waiting for the router") { transport.heldCount == 1 }
        transport.releaseNext()
        await sync.value
        XCTAssertTrue(vm.isConnected)

        let feed = Task { await vm.runLiveTrafficFeed() }
        await waitUntil("the live speed is being read") { transport.heldCount == 1 }
        let logout = Task { await vm.logoutSession() }
        await waitUntil("the app shows it is logged out") { vm.isLoggedOut }
        await settle()
        XCTAssertFalse(transport.router.paths().contains("/logout.cgi"))

        transport.releaseNext()
        await logout.value
        await feed.value
        XCTAssertTrue(transport.router.paths().contains("/logout.cgi"))
        XCTAssertEqual(loginCount(transport.router), 1, "the reading must not log in again after the logout")
        XCTAssertTrue(vm.isLoggedOut)
        XCTAssertFalse(vm.isConnected)
    }

    // MARK: Requested refresh

    @MainActor
    func testRefreshRequestedDuringASyncIsNotSkipped() async throws {
        let transport = HoldingTransport(holding: trafficPath)
        script(transport.router)
        let offline = try XCTUnwrap(HuaweiOntClient.parseDevices(Fixtures.devices).first { !$0.isOnline })
        transport.router.on("/html/bbsp/common/GetLanUserDevInfo.asp", "var UserDevList = new Array(null);")
        transport.router.on("/html/bbsp/userdevinfo/del.cgi", "")
        let vm = MonitorViewModel(settings: makeSettings(), transport: transport)

        // Two callers share the sync, like opening the app and pulling to refresh.
        let first = Task { await vm.refreshAll() }
        await waitUntil("the sync is waiting for the router") { transport.heldCount == 1 }
        let second = Task { await vm.refreshAll() }
        await settle()
        await vm.removeDevice(offline)
        XCTAssertTrue(vm.actionMessage?.hasPrefix("Removed") == true, vm.actionMessage ?? "")

        transport.releaseNext()
        await waitUntil("the change is followed by a sync of its own") { transport.heldCount == 1 }
        transport.releaseNext()
        await first.value
        await second.value
        XCTAssertTrue(vm.isConnected)
        XCTAssertEqual(transport.router.paths().filter { $0 == trafficPath }.count, 2)
    }

    // MARK: Fallback address

    @MainActor
    func testFallbackAddressIsSavedOnlyAfterLoggingInThere() async {
        let router = FakeTransport()
        script(router)
        router.fail(host: "192.168.2.1")
        router.fail(host: "192.168.100.1")
        let settings = makeSettings(host: "192.168.2.1")
        let vm = MonitorViewModel(settings: settings, transport: router)

        // Nothing answers at the other address either.
        await vm.useFallbackHost()
        XCTAssertEqual(settings.activeProfile?.host, "192.168.2.1")
        XCTAssertFalse(vm.isConnected)
        XCTAssertEqual(vm.connectionState, .offline)
        XCTAssertTrue(vm.shouldSuggestFallbackHost)
        XCTAssertTrue(vm.errorMessage?.contains("192.168.2.1") == true)

        // A router answers there but rejects this login, so it may be a different one.
        router.allow(host: "192.168.100.1")
        router.on("/login.cgi", Fixtures.loginPage)
        await vm.useFallbackHost()
        XCTAssertEqual(settings.activeProfile?.host, "192.168.2.1")
        XCTAssertFalse(vm.isConnected)

        router.on("/login.cgi", Fixtures.loginOk)
        await vm.useFallbackHost()
        XCTAssertEqual(settings.activeProfile?.host, "192.168.100.1")
        XCTAssertTrue(vm.isConnected)
        XCTAssertEqual(loginCount(router), 2, "the sync must reuse the session that proved the address")
    }

    // MARK: Diagnostics

    @MainActor
    func testStoppedDiagnosticKeepsItsOutput() async {
        let transport = HoldingTransport(holding: diagnosticPath)
        script(transport.router)
        let vm = MonitorViewModel(settings: makeSettings(), transport: transport)

        vm.startDiagnostic()
        await waitUntil("the ping request is running") { transport.heldCount == 1 }
        vm.stopDiagnostic()
        let stopped = vm.diagnosticOutput
        XCTAssertEqual(stopped.status, "Stopped")

        // `URLSession` reports the cancelled request as an error.
        transport.releaseNext(throwing: URLError(.cancelled))
        await settle()
        XCTAssertEqual(vm.diagnosticOutput, stopped)
        XCTAssertFalse(vm.isDiagnosing)
    }

    @MainActor
    func testStoppedDiagnosticDoesNotEndTheRunThatReplacedIt() async {
        let transport = HoldingTransport(holding: diagnosticPath)
        script(transport.router)
        let vm = MonitorViewModel(settings: makeSettings(), transport: transport)

        vm.startDiagnostic()
        await waitUntil("the first ping is running") { transport.heldCount == 1 }
        vm.stopDiagnostic()
        vm.startDiagnostic()
        await waitUntil("the second ping is running") { transport.heldCount == 2 }

        transport.releaseNext(throwing: URLError(.cancelled))
        await settle()
        XCTAssertTrue(vm.isDiagnosing)
        XCTAssertNil(vm.diagnosticOutput.status)

        vm.stopDiagnostic()
        transport.releaseNext(throwing: URLError(.cancelled))
    }

    @MainActor
    func testBackgroundingStopsADiagnostic() async {
        let transport = HoldingTransport(holding: diagnosticPath)
        script(transport.router)
        let vm = MonitorViewModel(settings: makeSettings(), transport: transport)

        vm.startDiagnostic()
        await waitUntil("the ping request is running") { transport.heldCount == 1 }
        await vm.endForegroundSession()
        XCTAssertFalse(vm.isDiagnosing)
        XCTAssertEqual(vm.diagnosticOutput.status, "Stopped")

        transport.releaseNext()
        await settle()
        XCTAssertEqual(loginCount(transport.router), 1)
    }

    // MARK: Midnight

    // The widget and the next launch take the saved usage for that of the day it was saved on.

    @MainActor
    func testBackgroundingAfterMidnightSavesNoUsageForTheNewDay() async throws {
        var isNextDay = false
        let vm = try await makeAppWithUsageToday(router: FakeTransport(), isNextDay: { isNextDay })

        isNextDay = true
        await vm.endForegroundSession()
        XCTAssertEqual(RouterSnapshotCache.load()?.todayDownloadBytes, 0)
    }

    @MainActor
    func testSyncingWithoutCountersAfterMidnightSavesNoUsageForTheNewDay() async throws {
        var isNextDay = false
        let router = FakeTransport()
        let vm = try await makeAppWithUsageToday(router: router, isNextDay: { isNextDay })

        isNextDay = true
        router.missing(trafficPath)
        await vm.refreshAll()
        XCTAssertTrue(vm.isTrafficUnavailable)
        XCTAssertEqual(RouterSnapshotCache.load()?.todayDownloadBytes, 0)
    }

    // MARK: Helpers

    /// A connected app that has recorded 3 GB today, and whose clock can move to tomorrow.
    @MainActor
    private func makeAppWithUsageToday(
        router: FakeTransport,
        isNextDay: @escaping () -> Bool
    ) async throws -> MonitorViewModel {
        script(router)
        let settings = makeSettings(now: {
            Calendar.current.date(byAdding: .day, value: isNextDay() ? 1 : 0, to: Date())!
        })
        let profileID = try XCTUnwrap(settings.activeProfile?.id)
        addTeardownBlock { @MainActor in
            RouterSnapshotCache.clear(ifMatchingProfileID: profileID.uuidString)
        }
        let vm = MonitorViewModel(settings: settings, transport: router)
        await vm.refreshAll()
        XCTAssertTrue(vm.isConnected)
        settings.recordTrafficCounters(
            download: 3_000_002_000, upload: 1_000, source: .wan32, for: profileID
        )
        XCTAssertEqual(settings.dataUsageSummary.todayDownloadBytes, 3_000_000_000)
        return vm
    }

    @MainActor
    private func makeSettings(
        host: String = "192.168.100.1",
        now: @escaping () -> Date = { Date() }
    ) -> SettingsStore {
        let suite = "RouterSessionLifecycleTests-\(UUID().uuidString)"
        addTeardownBlock { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let settings = SettingsStore(
            defaults: UserDefaults(suiteName: suite)!, passwordStore: InMemoryPasswordStore(), now: now
        )
        _ = settings.addProfile(RouterProfile(name: "Home", host: host, username: "root"), password: "secret")
        return settings
    }

    private func script(_ router: FakeTransport) {
        router.on("/asp/GetRandCount.asp", Fixtures.token)
        router.on("/login.cgi", Fixtures.loginOk)
        router.on("/index.asp", Fixtures.indexPage)
        router.on("/html/ssmp/common/GetRandToken.asp", Fixtures.token)
        router.on("/logout.cgi", "")
        router.on(trafficPath, Fixtures.pppStats(sent: "1000", received: "2000"))
        router.on("/html/bbsp/common/getwanlist.asp", Fixtures.wanList)
        router.on("/html/amp/common/getSmartDiagnoseResult.asp", Fixtures.smartDiagnose)
        router.on("/html/ssmp/common/getOpticTxRx.asp", Fixtures.opticTxRx)
        router.on("/html/amp/common/wlan_list.asp", Fixtures.wlanList(radio1: true, radio2: true))
        router.on("/html/ssmp/deviceinfo/deviceinfo.asp", Fixtures.deviceInfoPage)
        router.on("/html/bbsp/common/GetLanUserDevInfo.asp", Fixtures.devices)
        router.on("/html/bbsp/dhcpservercfg/dhcp2.asp", Fixtures.dhcpPage)
        router.on(diagnosticPath, "<html>diagnose page</html>")
    }

    private func loginCount(_ router: FakeTransport) -> Int {
        router.paths().filter { $0 == "/login.cgi" }.count
    }

    @MainActor
    private func waitUntil(
        _ expectation: String,
        file: StaticString = #filePath,
        line: UInt = #line,
        _ condition: @MainActor () -> Bool
    ) async {
        for _ in 0..<500 where !condition() {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertTrue(condition(), "Timed out waiting until \(expectation)", file: file, line: line)
    }

    /// Lets work that was just released run to its end.
    private func settle() async {
        try? await Task.sleep(nanoseconds: 100_000_000)
    }
}

/// Passes requests to a scripted router, but holds those to one path until the test releases them.
final class HoldingTransport: OntTransport, @unchecked Sendable {
    let router = FakeTransport()
    private let heldPrefix: String
    private let lock = NSLock()
    private var held: [CheckedContinuation<Void, Error>] = []

    init(holding heldPrefix: String) {
        self.heldPrefix = heldPrefix
    }

    var heldCount: Int {
        lock.lock(); defer { lock.unlock() }
        return held.count
    }

    /// Lets the oldest held request continue, or fails it with `error`.
    func releaseNext(throwing error: Error? = nil) {
        lock.lock()
        let next = held.isEmpty ? nil : held.removeFirst()
        lock.unlock()
        if let error { next?.resume(throwing: error) } else { next?.resume() }
    }

    func send(_ request: OntRequest, host: String) async throws -> String {
        if request.path.hasPrefix(heldPrefix) {
            try await withCheckedThrowingContinuation { hold($0) }
        }
        return try await router.send(request, host: host)
    }

    func resetSession(host: String) async {
        await router.resetSession(host: host)
    }

    private func hold(_ continuation: CheckedContinuation<Void, Error>) {
        lock.lock(); defer { lock.unlock() }
        held.append(continuation)
    }
}
