import Foundation
#if canImport(ActivityKit)
import ActivityKit

public struct LinkWaveActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        public var downloadRateBytesPerSec: Double
        public var uploadRateBytesPerSec: Double
        public var todayTotalBytes: UInt64
        public var rxPowerDbm: Double?
        public var onlineClientCount: Int
        public var isSpeedTestActive: Bool
        public var speedTestPhase: String?
        public var updatedAt: Date
        public init(downloadRateBytesPerSec: Double = 0, uploadRateBytesPerSec: Double = 0, todayTotalBytes: UInt64 = 0, rxPowerDbm: Double? = nil, onlineClientCount: Int = 0, isSpeedTestActive: Bool = false, speedTestPhase: String? = nil, updatedAt: Date = Date()) {
            self.downloadRateBytesPerSec = downloadRateBytesPerSec
            self.uploadRateBytesPerSec = uploadRateBytesPerSec
            self.todayTotalBytes = todayTotalBytes
            self.rxPowerDbm = rxPowerDbm
            self.onlineClientCount = onlineClientCount
            self.isSpeedTestActive = isSpeedTestActive
            self.speedTestPhase = speedTestPhase
            self.updatedAt = updatedAt
        }
    }
    public var routerName: String
    public init(routerName: String) { self.routerName = routerName }
}
#endif
