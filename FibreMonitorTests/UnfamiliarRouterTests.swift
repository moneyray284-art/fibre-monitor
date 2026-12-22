import XCTest
@testable import FibreMonitor

/// Huawei routers from other providers: missing pages, different login replies, and the report about them.
final class UnfamiliarRouterTests: XCTestCase {
    private let creds = HuaweiOntClient.Credentials(host: "192.168.100.1", username: "root", password: "p@ss+word")
    private let pppPath = "/html/bbsp/common/get_wan_list_pppwanstat.asp"
    private let ipPath = "/html/bbsp/common/get_wan_list_ipwanstat.asp"
    private let opticPath = "/html/amp/opticinfo/opticinfo.asp"
    private let tokenPath = "/html/ssmp/common/GetRandToken.asp"

    // MARK: Missing pages

    @MainActor
    func testSyncStaysConnectedWithoutTheSpeedPages() async {
        let router = fullRouter()
        router.missing(pppPath, ipPath, opticPath)
        let vm = MonitorViewModel(settings: makeSettings(), transport: router)

        await vm.refreshAll()
        XCTAssertTrue(vm.isConnected)
        XCTAssertEqual(vm.connectionState, .connected)
        XCTAssertTrue(vm.isTrafficUnavailable)
        XCTAssertTrue(vm.isForegroundSessionReady)
        XCTAssertEqual(vm.devices.count, 3)
        XCTAssertNotNil(vm.lastUpdate)
        XCTAssertNil(vm.errorMessage)

        let logins = loginCount(router)
        XCTAssertLessThanOrEqual(logins, 2)
        await vm.refreshAll()
        XCTAssertTrue(vm.isConnected)
        XCTAssertEqual(loginCount(router), logins, "a missing page must not cause another login on every sync")
    }

    @MainActor
    func testSyncIsOfflineWhenNoPageHasRouterData() async {
        let router = loginRouter()
        router.missing("/html/bbsp/", "/html/amp/")
        let vm = MonitorViewModel(settings: makeSettings(), transport: router)

        await vm.refreshAll()
        XCTAssertFalse(vm.isConnected)
        XCTAssertFalse(vm.isTrafficUnavailable)
        XCTAssertEqual(vm.connectionState, .offline)
        XCTAssertEqual(vm.errorMessage, OntError.pageUnavailable(pppPath).errorDescription)
    }

    func testMissingPagesShareOneExtraLogin() async {
        let router = loginRouter()
        router.missing(pppPath, ipPath, opticPath)
        let client = HuaweiOntClient(credentials: creds, transport: router)

        for _ in 0..<2 {
            do { _ = try await client.pollTraffic(); XCTFail("expected a missing page") } catch {
                XCTAssertEqual(error as? OntError, .pageUnavailable(pppPath))
            }
            XCTAssertEqual(loginCount(router), 2)
        }
    }

    func testFibreCountersReplaceMissingWanPages() async throws {
        let router = loginRouter()
        router.missing(pppPath, ipPath)
        router.on(opticPath, Fixtures.gnmtnOpticInfo(sent: "8014968164", received: "218688461836"))
        let client = HuaweiOntClient(credentials: creds, transport: router)

        let traffic = try await client.pollTraffic()
        XCTAssertEqual(traffic.cumulativeCounterSource, .gponOptic64)
        XCTAssertEqual(traffic.cumulativeDownloadBytes, 218_688_461_836)
    }

    func testAPageThatWorkedBeforeGetsAFreshLogin() async throws {
        let router = loginRouter()
        router.on(pppPath, Fixtures.pppStats(sent: "1000", received: "2000"))
        let client = HuaweiOntClient(credentials: creds, transport: router)
        _ = try await client.pollTraffic()

        // Some firmware could answer 404 once the session has expired.
        router.failNext(pppPath, with: OntError.pageUnavailable(pppPath))
        _ = try await client.pollTraffic()
        XCTAssertEqual(loginCount(router), 2)
    }

    // MARK: Login replies

    func testReplyThatReturnsToTheStartPageIsARejectedLogin() async {
        let router = loginRouter()
        router.on("/login.cgi", redirect(to: "/"))
        router.on("/index.asp", Fixtures.loginPage)
        await assertLogin(router, failsWith: .loginRejected, blockedAs: .invalidCredentials)
    }

    func testUnknownReplyIsNotCalledAWrongPassword() async {
        let router = loginRouter()
        router.on("/login.cgi", "{\"result\": 7}")
        router.on("/index.asp", "<html></html>")
        await assertLogin(router, failsWith: .loginNotRecognized, blockedAs: .loginNotRecognized)
    }

    func testRouterWithoutTheTokenPageNeverReceivesThePassword() async {
        let router = loginRouter()
        router.missing("/asp/GetRandCount.asp")
        let client = HuaweiOntClient(credentials: creds, transport: router)
        do { try await client.login(); XCTFail("expected an unknown login") } catch {
            XCTAssertEqual(error as? OntError, .loginNotRecognized)
        }
        XCTAssertEqual(loginCount(router), 0)
    }

    func testUnknownReplyCountsAsALoginWhenTheSessionWorks() async throws {
        let router = loginRouter()
        router.on("/login.cgi", redirect(to: "/main.asp"))
        let client = HuaweiOntClient(credentials: creds, transport: router)
        try await client.login()
        let identity = await client.detectedIdentity
        XCTAssertEqual(identity?.model, "HG8145X6-10")
    }

    func testAPublicMainPageIsNotProofOfALogin() async {
        let router = loginRouter()
        router.on("/login.cgi", redirect(to: "/main.asp"))
        router.on(tokenPath, Fixtures.loginPage)
        await assertLogin(router, failsWith: .loginNotRecognized, blockedAs: .loginNotRecognized)
    }

    @MainActor
    func testRefusalsAndHttpsRoutersAreExplained() {
        let refused = URLError(.badServerResponse, userInfo: [URLSessionOntTransport.statusCodeKey: 403])
        XCTAssertEqual(MonitorViewModel.describe(refused), "The router refused the request (HTTP 403).")
        XCTAssertEqual(MonitorViewModel.describe(URLError(.badServerResponse)), "The router refused the request.")
        XCTAssertTrue(MonitorViewModel.describe(URLError(.serverCertificateUntrusted)).contains("HTTPS"))
    }

    // MARK: Connection report

    @MainActor
    func testReportDescribesTheLoginWithoutPrivateDetails() async {
        let router = FakeTransport()
        // Registered first, so it only answers paths without a route of their own.
        router.on("/", """
        <html><head><title>EG8145V5</title><script src="/resource/common/sha256.js"></script>
        <script>var ProductName = 'EG8145V5'; var CfgMode = 'TELECEL';</script></head>
        <body><form action="login.cgi"><input id="txt_Username"/></form></body></html>
        """)
        router.on("/asp/GetRandCount.asp", Fixtures.token)
        router.on("/login.cgi", Fixtures.loginPage)
        let vm = MonitorViewModel(settings: makeSettings(username: "private-user"), transport: router)
        await vm.refreshAll()
        let report = await vm.makeConnectionReport()

        for expected in [
            "Router: Huawei ONT at 192.168.100.1",
            "Username: changed from the app's default",
            "Status: invalidCredentials",
            "Title: EG8145V5",
            "Model: EG8145V5",
            "Mode: TELECEL",
            "Password handling: sha256",
            "/resource/common/sha256.js",
            "POST 192.168.100.1/asp/GetRandCount.asp: data",
            "POST 192.168.100.1/login.cgi: login page",
        ] {
            XCTAssertTrue(report.contains(expected), "missing \"\(expected)\" in:\n\(report)")
        }
        for secret in [
            creds.password,
            Data(creds.password.utf8).base64EncodedString(),
            HuaweiJs.clean(Fixtures.token),
            "private-user",
        ] {
            XCTAssertFalse(report.contains(secret))
        }
        XCTAssertEqual(loginCount(router), 1, "the report must not try the password again")
    }

    func testRequestLogNamesOutcomesWithoutQuotingReplies() {
        XCTAssertEqual(RouterRequestLog.outcome(of: Fixtures.loginOk), "sent to index.asp")
        XCTAssertEqual(RouterRequestLog.outcome(of: Fixtures.loginPage), "login page")
        XCTAssertEqual(RouterRequestLog.outcome(of: Fixtures.token), "data")
        XCTAssertEqual(RouterRequestLog.outcome(of: ""), "empty reply")
        XCTAssertFalse(RouterRequestLog.outcome(of: Fixtures.gnmtnWlanBasic()).contains("pass-word"))

        let refused = URLError(.badServerResponse, userInfo: [URLSessionOntTransport.statusCodeKey: 403])
        XCTAssertEqual(RouterRequestLog.outcome(of: refused), "refused (HTTP 403)")
        XCTAssertEqual(RouterRequestLog.outcome(of: OntError.pageUnavailable("/x.asp")), "not found (HTTP 404)")
        XCTAssertEqual(
            RouterRequestLog.outcome(of: URLError(.serverCertificateUntrusted)),
            "HTTPS certificate not trusted"
        )
    }

    func testRequestLogMergesRepeatsAndDropsQueries() {
        let log = RouterRequestLog()
        log.record(.init(.get, "/a.asp?_=1"), host: "192.168.100.1", outcome: "data")
        log.record(.init(.get, "/a.asp?_=2"), host: "192.168.100.1", outcome: "data")
        log.record(.init(.get, "/a.asp?_=3"), host: "192.168.100.1", outcome: "timed out")
        XCTAssertEqual(log.entries.map(\.path), ["/a.asp", "/a.asp"])
        XCTAssertEqual(log.entries.map(\.count), [2, 1])
    }

    // MARK: Helpers

    private func loginRouter() -> FakeTransport {
        let router = FakeTransport()
        router.on("/asp/GetRandCount.asp", Fixtures.token)
        router.on("/login.cgi", Fixtures.loginOk)
        router.on("/index.asp", Fixtures.indexPage)
        router.on(tokenPath, Fixtures.token)
        return router
    }

    private func fullRouter() -> FakeTransport {
        let router = loginRouter()
        router.on("/html/bbsp/common/getwanlist.asp", Fixtures.wanList)
        router.on("/html/amp/common/getSmartDiagnoseResult.asp", Fixtures.smartDiagnose)
        router.on("/html/ssmp/common/getOpticTxRx.asp", Fixtures.opticTxRx)
        router.on("/html/amp/common/wlan_list.asp", Fixtures.wlanList(radio1: true, radio2: true))
        router.on("/html/ssmp/deviceinfo/deviceinfo.asp", Fixtures.deviceInfoPage)
        router.on("/html/bbsp/common/GetLanUserDevInfo.asp", Fixtures.devices)
        router.on("/html/bbsp/dhcpservercfg/dhcp2.asp", Fixtures.dhcpPage)
        return router
    }

    private func redirect(to page: String) -> String {
        "<html><head><script>var pageName = '\(page)'; top.location.replace(pageName);</script></head></html>"
    }

    private func loginCount(_ router: FakeTransport) -> Int {
        router.paths().filter { $0 == "/login.cgi" }.count
    }

    /// Checks the error, and that a second try is stopped before the router sees the password again.
    private func assertLogin(
        _ router: FakeTransport,
        failsWith expected: OntError,
        blockedAs failure: RouterAuthFailure,
        file: StaticString = #filePath,
        line: UInt = #line
    ) async {
        let client = HuaweiOntClient(credentials: creds, transport: router)
        for _ in 0..<2 {
            do {
                try await client.login()
                XCTFail("expected \(expected)", file: file, line: line)
            } catch {
                XCTAssertEqual(error as? OntError, expected, file: file, line: line)
            }
        }
        let blocked = await client.loginFailure()
        XCTAssertEqual(blocked, failure, file: file, line: line)
        XCTAssertEqual(loginCount(router), 1, file: file, line: line)
    }

    @MainActor
    private func makeSettings(username: String = "root") -> SettingsStore {
        let suite = "UnfamiliarRouterTests-\(UUID().uuidString)"
        addTeardownBlock { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let settings = SettingsStore(defaults: UserDefaults(suiteName: suite)!, passwordStore: InMemoryPasswordStore())
        _ = settings.addProfile(
            RouterProfile(name: "Telecel Fibre", host: creds.host, username: username),
            password: creds.password
        )
        return settings
    }
}
