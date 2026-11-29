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

    private func sample(_ rttMs: Double?, reusedConnection: Bool) -> LatencyProbeSample {
        LatencyProbeSample(rttMs: rttMs, reusedConnection: reusedConnection)
    }
}