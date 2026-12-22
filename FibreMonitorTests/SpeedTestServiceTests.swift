import UIKit
import XCTest
@testable import FibreMonitor

final class SpeedTestServiceTests: XCTestCase {
    func testLatencyStatsUsesValidReusedSamplesWhenOtherConnectionsAreNotReused() {
        let samples = [
            sample(200, reusedConnection: false),
            sample(20, reusedConnection: true),
            sample(150, reusedConnection: false),
            sample(22, reusedConnection: true),
            sample(nil, reusedConnection: true),
            sample(24, reusedConnection: true),
            sample(26, reusedConnection: true),
            sample(28, reusedConnection: true)
        ]

        let stats = SpeedTestEngine.latencyStats(from: samples)

        XCTAssertEqual(stats?.pingMs, 22)
        XCTAssertEqual(stats?.jitterMs, 2)
    }

    func testLatencyStatsRequiresAtLeastFourValidReusedSamples() {
        let samples = [
            sample(20, reusedConnection: true),
            sample(22, reusedConnection: true),
            sample(24, reusedConnection: true),
            sample(100, reusedConnection: false),
            sample(nil, reusedConnection: true),
            sample(0, reusedConnection: true),
            sample(.nan, reusedConnection: true),
            sample(.infinity, reusedConnection: true)
        ]

        XCTAssertNil(SpeedTestEngine.latencyStats(from: samples))
    }

    func testCloudflareColoResolutionMapsAccraAndHandlesUnknownCodes() {
        let accra = SpeedTestEngine.describeCloudflareColo("acc")
        XCTAssertEqual(accra.location, "Accra, GH (ACC)")
        XCTAssertEqual(accra.countryCode, "GH")

        let unknown = SpeedTestEngine.describeCloudflareColo("XYZ")
        XCTAssertEqual(unknown.location, "XYZ")
        XCTAssertNil(unknown.countryCode)
    }

    func testRankProbedCandidatesPrefersInCountryAndLowestLatency() {
        let dummyURL = URL(string: "https://example.com/test")!
        let localFast = SpeedTestEngine.ServerCandidate(
            info: SpeedTestServerInfo(provider: "Fast.com", location: "Accra, GH", countryCode: "GH"),
            latencyURL: dummyURL,
            sendRangeHeaderOnPing: true,
            downloadURLs: [dummyURL],
            uploadURLs: [dummyURL],
            requiresDedicatedSessions: false
        )
        let localCloudflare = SpeedTestEngine.ServerCandidate(
            info: SpeedTestServerInfo(provider: "Cloudflare", location: "Accra, GH (ACC)", countryCode: "GH"),
            latencyURL: dummyURL,
            sendRangeHeaderOnPing: false,
            downloadURLs: [dummyURL],
            uploadURLs: [dummyURL],
            requiresDedicatedSessions: true
        )
        let foreignApple = SpeedTestEngine.ServerCandidate(
            info: SpeedTestServerInfo(provider: "Apple CDN", location: "Auto", countryCode: nil),
            latencyURL: dummyURL,
            sendRangeHeaderOnPing: true,
            downloadURLs: [dummyURL],
            uploadURLs: [dummyURL],
            requiresDedicatedSessions: true
        )

        let ranked = SpeedTestEngine.rankProbedCandidates(
            [
                (foreignApple, 11.0),
                (localFast, 12.0),
                (localCloudflare, 6.0)
            ],
            clientCountry: "GH"
        )

        XCTAssertEqual(ranked.map(\.info.provider), ["Cloudflare", "Fast.com", "Apple CDN"])
    }

    func testSpeedTestGradeAccountsForThroughputLatencyAndBufferbloat() {
        XCTAssertEqual(
            SpeedTestGrade.evaluate(downMbps: 185, upMbps: 92, pingMs: 6, jitterMs: 1.1, downloadLoadedPingMs: 14, uploadLoadedPingMs: 18),
            .aPlus
        )
        // High bufferbloat (+40 ms) drops A+ down to A
        XCTAssertEqual(
            SpeedTestGrade.evaluate(downMbps: 185, upMbps: 92, pingMs: 6, jitterMs: 1.1, downloadLoadedPingMs: 46, uploadLoadedPingMs: 42),
            .a
        )
        XCTAssertEqual(
            SpeedTestGrade.evaluate(downMbps: 35, upMbps: 10, pingMs: 45, jitterMs: 12),
            .b
        )
        XCTAssertEqual(
            SpeedTestGrade.evaluate(downMbps: 12, upMbps: 4, pingMs: 85, jitterMs: 25),
            .c
        )
        XCTAssertEqual(
            SpeedTestGrade.evaluate(downMbps: 4, upMbps: 1, pingMs: 140, jitterMs: 40),
            .d
        )
    }

    func testSpeedTestRecordDecodesLegacyPayloadWithoutOptionalFields() throws {
        let legacyJSON = """
        {
          "id": "11111111-1111-1111-1111-111111111111",
          "timestamp": 750000000,
          "pingMs": 12.5,
          "jitterMs": 1.8,
          "downMbps": 150.2,
          "upMbps": 75.4
        }
        """
        let decoded = try JSONDecoder().decode(SpeedTestRecord.self, from: Data(legacyJSON.utf8))
        XCTAssertEqual(decoded.pingMs, 12.5)
        XCTAssertEqual(decoded.downMbps, 150.2)
        XCTAssertNil(decoded.downloadLoadedPingMs)
        XCTAssertNil(decoded.uploadLoadedPingMs)
        XCTAssertNil(decoded.server)
    }

    func testTrimmedMeanDiscardsLowest30PercentAndHighest10Percent() {
        let samples = [10.0, 20, 30, 100, 100, 100, 100, 100, 100, 500]
        let mean = SpeedTestEngine.trimmedMean(of: samples)
        XCTAssertEqual(mean ?? 0, 100.0, accuracy: 0.001)
    }

    // MARK: Transfers

    func testCloudflareDownloadStaysBelowTheSizeItRefuses() {
        XCTAssertLessThan(SpeedTestEngine.cloudflareDownloadBytes, 100_000_000)
    }

    func testTransferReportsTheStatusOfARefusedDownload() async {
        let session = HTTPTransferSession(protocolClasses: [StatusCodeProtocol.self])
        defer { session.finish() }
        let received = LockedCounter()

        do {
            _ = try await session.download(StatusCodeProtocol.url(status: 403), counters: [received])
            XCTFail("a refused download must throw")
        } catch {
            XCTAssertEqual(error as? TransferRejection, TransferRejection(statusCode: 403))
        }
        XCTAssertEqual(received.total, 0)
    }

    func testTransferCountsTheBytesItReceives() async throws {
        let session = HTTPTransferSession(protocolClasses: [StatusCodeProtocol.self])
        defer { session.finish() }
        let received = LockedCounter()

        let bytes = try await session.download(StatusCodeProtocol.url(status: 200), counters: [received])

        XCTAssertEqual(bytes, Int64(StatusCodeProtocol.body.count))
        XCTAssertEqual(received.total, bytes)
    }

    func testStreamReconnectsAfterADroppedRequest() async {
        let attempts = LockedCounter()
        let isHealthy = await SpeedTestEngine.runTransferStream(
            until: Date().addingTimeInterval(0.5),
            retryDelayNanoseconds: 1_000_000
        ) {
            attempts.add(1)
            if attempts.total == 1 { throw URLError(.networkConnectionLost) }
            try await Task.sleep(nanoseconds: 10_000_000)
            return 1
        }

        XCTAssertTrue(isHealthy)
        XCTAssertGreaterThan(attempts.total, 1)
    }

    func testStreamGivesUpWhenItKeepsFailing() async {
        let failures: [Error] = [URLError(.networkConnectionLost), TransferRejection(statusCode: 503)]
        for failure in failures {
            let attempts = LockedCounter()
            let isHealthy = await SpeedTestEngine.runTransferStream(
                until: Date().addingTimeInterval(10),
                retryDelayNanoseconds: 1_000_000
            ) {
                attempts.add(1)
                throw failure
            }

            XCTAssertFalse(isHealthy)
            XCTAssertEqual(attempts.total, Int64(SpeedTestEngine.maxConsecutiveStreamFailures))
        }
    }

    func testStreamDoesNotRetryWhenTheServerRefusesIt() async {
        let attempts = LockedCounter()
        let isHealthy = await SpeedTestEngine.runTransferStream(until: Date().addingTimeInterval(10)) {
            attempts.add(1)
            throw TransferRejection(statusCode: 403)
        }

        XCTAssertFalse(isHealthy)
        XCTAssertEqual(attempts.total, 1)
    }

    func testCancelledStreamIsNotCountedAsFailed() async {
        let stream = Task {
            await SpeedTestEngine.runTransferStream(until: Date().addingTimeInterval(30)) {
                try await Task.sleep(nanoseconds: 30_000_000_000)
                return 1
            }
        }
        stream.cancel()

        let isHealthy = await stream.value
        XCTAssertTrue(isHealthy)
    }

    func testTestStopsEarlyOnceTooFewStreamsAreLeft() {
        XCTAssertTrue(SpeedTestEngine.canStillFinish(failedStreams: 0))
        XCTAssertTrue(SpeedTestEngine.canStillFinish(failedStreams: 1))
        XCTAssertFalse(SpeedTestEngine.canStillFinish(failedStreams: 2))
        XCTAssertFalse(SpeedTestEngine.canStillFinish(failedStreams: SpeedTestEngine.streamCount))
    }

    // MARK: Cancelling

    func testRequestsOnAFinishedSessionThrowInsteadOfCrashing() async {
        let probes = LatencyProbeSession()
        probes.finish()
        do {
            _ = try await probes.probe(StatusCodeProtocol.url(status: 200))
            XCTFail("a finished session must not start a probe")
        } catch {
            XCTAssertTrue(error is CancellationError)
        }

        let transfers = HTTPTransferSession(protocolClasses: [StatusCodeProtocol.self])
        transfers.finish()
        do {
            _ = try await transfers.download(StatusCodeProtocol.url(status: 200), counters: [])
            XCTFail("a finished session must not start a transfer")
        } catch {
            XCTAssertTrue(error is CancellationError)
        }
    }

    func testProbeStartedInACancelledTaskStillReturns() async {
        let probes = LatencyProbeSession()
        defer { probes.finish() }
        let probe = Task { () -> Bool in
            while !Task.isCancelled { await Task.yield() }
            do {
                _ = try await probes.probe(StatusCodeProtocol.url(status: 200))
                return false
            } catch {
                return true
            }
        }
        probe.cancel()

        let didThrow = await probe.value
        XCTAssertTrue(didThrow)
    }

    @MainActor
    func testLeavingTheAppStopsTheTestAndKeepsThePreviousResult() async throws {
        let suite = "SpeedTestServiceTests-\(UUID().uuidString)"
        addTeardownBlock { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let settings = SettingsStore(defaults: UserDefaults(suiteName: suite)!, passwordStore: InMemoryPasswordStore())
        let viewModel = MonitorViewModel(settings: settings, transport: FakeTransport())
        let coordinator = SpeedTestCoordinator(viewModel: viewModel)
        let previous = SpeedTestRecord(pingMs: 8, jitterMs: 1, downMbps: 150, upMbps: 70)
        viewModel.restoreActiveSpeedTestRecord(previous)

        coordinator.stopForBackground()
        XCTAssertNil(coordinator.errorMessage, "nothing to report when no test is running")

        coordinator.startSpeedTest()
        XCTAssertTrue(coordinator.isRunning)
        XCTAssertTrue(UIApplication.shared.isIdleTimerDisabled)

        coordinator.stopForBackground()
        XCTAssertFalse(coordinator.isRunning)
        XCTAssertFalse(UIApplication.shared.isIdleTimerDisabled)
        let message = try XCTUnwrap(coordinator.errorMessage)

        // The cancelled engine finishes a moment later and must not overwrite either of these.
        try await Task.sleep(nanoseconds: 300_000_000)
        XCTAssertEqual(coordinator.errorMessage, message)
        XCTAssertEqual(viewModel.activeSpeedTestRecord, previous)
    }

    // MARK: Latency under load

    func testUnansweredProbesCountAsSlowLoadedPing() {
        let recorder = LoadedLatencyRecorder()
        recorder.addUnanswered(waitedMs: 4_500, error: URLError(.timedOut))
        recorder.addUnanswered(waitedMs: 2_600, error: URLError(.cancelled))

        XCTAssertEqual(recorder.medianMs, 3_550)
        XCTAssertEqual(
            SpeedTestGrade.evaluate(downMbps: 185, upMbps: 92, pingMs: 6, jitterMs: 1.1, downloadLoadedPingMs: recorder.medianMs),
            .b
        )
    }

    func testProbesCutOffByTheEndOfTheTestAreIgnored() {
        let recorder = LoadedLatencyRecorder()
        recorder.add(20)
        recorder.addUnanswered(waitedMs: 15, error: URLError(.cancelled))
        recorder.addUnanswered(waitedMs: 2_000, error: URLError(.networkConnectionLost))
        recorder.addUnanswered(waitedMs: 2_000, error: CancellationError())

        XCTAssertEqual(recorder.medianMs, 20)
    }

    private func sample(_ rttMs: Double?, reusedConnection: Bool) -> LatencyProbeSample {
        LatencyProbeSample(rttMs: rttMs, reusedConnection: reusedConnection)
    }
}

/// Answers every request with the status code in its path.
private final class StatusCodeProtocol: URLProtocol {
    static let body = Data("speed".utf8)

    static func url(status: Int) -> URL { URL(string: "https://speedtest.invalid/\(status)")! }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url, let status = Int(url.lastPathComponent),
              let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: nil) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Self.body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
