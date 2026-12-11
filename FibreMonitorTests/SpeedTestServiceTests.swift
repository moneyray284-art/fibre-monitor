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

    private func sample(_ rttMs: Double?, reusedConnection: Bool) -> LatencyProbeSample {
        LatencyProbeSample(rttMs: rttMs, reusedConnection: reusedConnection)
    }
}
