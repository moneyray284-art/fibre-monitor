import XCTest
@testable import FibreMonitor

/// Routers with several WAN connections: speed and usage must come from the internet one.
final class InternetConnectionTests: XCTestCase {
    private let pppPath = "/html/bbsp/common/get_wan_list_pppwanstat.asp"
    private let ipPath = "/html/bbsp/common/get_wan_list_ipwanstat.asp"
    private let opticPath = "/html/amp/opticinfo/opticinfo.asp"
    private let management = Fixtures.managementWan
    private let pppInternet = "InternetGatewayDevice.WANDevice.1.WANConnectionDevice.2.WANPPPConnection.1"
    private let ipInternet = "InternetGatewayDevice.WANDevice.1.WANConnectionDevice.2.WANIPConnection.1"

    func testSpeedFollowsTheInternetConnection() async throws {
        let router = FakeTransport()
        script(router, internet: pppInternet)
        router.on(pppPath,
                  Fixtures.wanStats((management, 10, 20), (pppInternet, 1_000, 2_000)),
                  Fixtures.wanStats((management, 90_000_000, 90_000_000), (pppInternet, 251_000, 2_502_000)))
        try await assertTenMegabits(from: pppInternet, client: makeClient(router))
        XCTAssertFalse(router.paths().contains(ipPath), "the first page already has the internet connection")
    }

    func testSpeedFollowsAnInternetConnectionOnTheSecondPage() async throws {
        let router = FakeTransport()
        script(router, internet: ipInternet)
        router.on(pppPath, Fixtures.wanStats((management, 10, 20)))
        router.on(ipPath,
                  Fixtures.wanStats((ipInternet, 1_000, 2_000)),
                  Fixtures.wanStats((ipInternet, 251_000, 2_502_000)))
        try await assertTenMegabits(from: ipInternet, client: makeClient(router))
    }

    func testConnectionFoundDuringTheReadingIsUsedForIt() async throws {
        let transport = HoldingTransport(holding: opticPath)
        script(transport.router, internet: ipInternet)
        transport.router.on(pppPath, Fixtures.wanStats((management, 10, 20)))
        transport.router.on(ipPath, Fixtures.wanStats((ipInternet, 1_000, 2_000)))
        let client = makeClient(transport)

        let reading = Task { try await client.pollTraffic() }
        for _ in 0..<500 where transport.heldCount == 0 {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        _ = try await client.fetchWan()
        transport.releaseNext()
        let traffic = try await reading.value
        XCTAssertEqual(traffic.cumulativeDownloadBytes, 2_000)
        XCTAssertEqual(traffic.cumulativeCounterInterface, ipInternet)
    }

    func testFirstListedConnectionKeepsItsSavedBaseline() async throws {
        let router = FakeTransport()
        script(router, internet: ipInternet)
        router.on("/html/bbsp/common/getwanlist.asp", Fixtures.wanList)
        router.on(pppPath, Fixtures.pppStats(sent: "1000", received: "2000"))
        let traffic = try await makeClient(router).pollTraffic()
        XCTAssertEqual(traffic.cumulativeDownloadBytes, 2_000)
        XCTAssertNil(traffic.cumulativeCounterInterface)
    }

    func testAnotherConnectionIsNotUsedWhenTheInternetPageIsMissing() async {
        let router = FakeTransport()
        script(router, internet: ipInternet)
        router.on(pppPath, Fixtures.wanStats((management, 10, 20)))
        router.missing(ipPath)
        do {
            _ = try await makeClient(router).pollTraffic()
            XCTFail("expected a missing page")
        } catch {
            XCTAssertEqual(error as? OntError, .pageUnavailable(ipPath))
        }
    }

    func testAnOutageStillShowsTheInternetConnection() {
        let wan = HuaweiOntClient.parseWan(Fixtures.managedWanList(internet: pppInternet, status: "Disconnected"))
        XCTAssertEqual(wan.domain, pppInternet)
        XCTAssertFalse(wan.isConnected)
    }

    @MainActor
    func testUsageStartsANewBaselineForAnotherConnection() {
        let suite = "InternetConnectionTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = SettingsStore(defaults: defaults, passwordStore: InMemoryPasswordStore())
        let profile = settings.addProfile(RouterProfile.mtnTemplate(), password: "test-password")

        let now = Date()
        let samples: [(bytes: UInt64, interface: String?)] = [
            (1_000_000, nil), (900_000_000, pppInternet), (900_005_000, pppInternet),
        ]
        for (index, sample) in samples.enumerated() {
            settings.recordTrafficCounters(
                download: sample.bytes,
                upload: sample.bytes,
                source: .wan32,
                interface: sample.interface,
                for: profile.id,
                at: now.addingTimeInterval(Double(index))
            )
        }
        XCTAssertEqual(settings.dataUsageSummary.totalDownloadBytes, 5_000)
        XCTAssertEqual(settings.dataUsageSummary.totalUploadBytes, 5_000)
    }

    // MARK: Helpers

    private func script(_ router: FakeTransport, internet: String) {
        router.on("/asp/GetRandCount.asp", Fixtures.token)
        router.on("/login.cgi", Fixtures.loginOk)
        router.on("/index.asp", Fixtures.indexPage)
        router.on("/html/ssmp/common/GetRandToken.asp", Fixtures.token)
        router.on("/html/bbsp/common/getwanlist.asp", Fixtures.managedWanList(internet: internet))
    }

    private func makeClient(_ transport: OntTransport) -> HuaweiOntClient {
        HuaweiOntClient(
            credentials: .init(host: "192.168.100.1", username: "root", password: "p@ss+word"),
            transport: transport
        )
    }

    /// Expects 2,000 bytes at first, then 2.5 MB down and 250 kB up in two seconds.
    private func assertTenMegabits(
        from interface: String,
        client: HuaweiOntClient,
        file: StaticString = #filePath,
        line: UInt = #line
    ) async throws {
        let start = Date()
        let first = try await client.pollTraffic(now: start)
        XCTAssertEqual(first.cumulativeDownloadBytes, 2_000, file: file, line: line)
        XCTAssertEqual(first.cumulativeCounterInterface, interface, file: file, line: line)
        let second = try await client.pollTraffic(now: start.addingTimeInterval(2))
        XCTAssertEqual(second.downloadMbps, 10, accuracy: 0.0001, file: file, line: line)
        XCTAssertEqual(second.uploadMbps, 1, accuracy: 0.0001, file: file, line: line)
    }
}
