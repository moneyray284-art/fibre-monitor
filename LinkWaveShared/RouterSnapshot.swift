import Foundation

public struct RouterSnapshot: Codable, Sendable {
    public var routerProfileID: String?
    public var routerHost: String?
    public var routerModel: String?
    public var routerName: String?
    public var rxPowerDbm: Double?
    public var todayDownloadBytes: UInt64
    public var todayUploadBytes: UInt64
    public var todayTotalBytes: UInt64
    public var monthDownloadBytes: UInt64
    public var monthUploadBytes: UInt64
    public var monthTotalBytes: UInt64
    public var dailyAverageBytes: UInt64?
    public var activeAccentHex: String?
    public var onlineClientCount: Int
    public var offlineClientCount: Int?
    public var pppoeUptimeSeconds: Int?
    public var updatedAt: Date

    public init(routerProfileID: String? = nil, routerHost: String? = nil, routerModel: String? = nil, routerName: String? = nil,
                rxPowerDbm: Double? = nil, todayDownloadBytes: UInt64 = 0, todayUploadBytes: UInt64 = 0, todayTotalBytes: UInt64 = 0,
                monthDownloadBytes: UInt64 = 0, monthUploadBytes: UInt64 = 0, monthTotalBytes: UInt64 = 0,
                dailyAverageBytes: UInt64? = nil, activeAccentHex: String? = nil, onlineClientCount: Int = 0,
                offlineClientCount: Int? = nil, pppoeUptimeSeconds: Int? = nil, updatedAt: Date = Date()) {
        self.routerProfileID = routerProfileID; self.routerHost = routerHost; self.routerModel = routerModel; self.routerName = routerName
        self.rxPowerDbm = rxPowerDbm; self.todayDownloadBytes = todayDownloadBytes; self.todayUploadBytes = todayUploadBytes
        self.todayTotalBytes = todayTotalBytes; self.monthDownloadBytes = monthDownloadBytes; self.monthUploadBytes = monthUploadBytes
        self.monthTotalBytes = monthTotalBytes; self.dailyAverageBytes = dailyAverageBytes; self.activeAccentHex = activeAccentHex
        self.onlineClientCount = onlineClientCount; self.offlineClientCount = offlineClientCount
        self.pppoeUptimeSeconds = pppoeUptimeSeconds; self.updatedAt = updatedAt
    }

    private enum CodingKeys: String, CodingKey {
        case routerProfileID, routerHost, routerModel, routerName, rxPowerDbm, todayDownloadBytes, todayUploadBytes, todayTotalBytes
        case monthDownloadBytes, monthUploadBytes, monthTotalBytes, dailyAverageBytes, activeAccentHex
        case onlineClientCount, offlineClientCount, pppoeUptimeSeconds, updatedAt
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        routerProfileID = try? values.decodeIfPresent(String.self, forKey: .routerProfileID)
        routerHost = try? values.decodeIfPresent(String.self, forKey: .routerHost)
        routerModel = try? values.decodeIfPresent(String.self, forKey: .routerModel)
        routerName = try? values.decodeIfPresent(String.self, forKey: .routerName)
        rxPowerDbm = try? values.decodeIfPresent(Double.self, forKey: .rxPowerDbm)
        todayDownloadBytes = (try? values.decodeIfPresent(UInt64.self, forKey: .todayDownloadBytes)) ?? 0
        todayUploadBytes = (try? values.decodeIfPresent(UInt64.self, forKey: .todayUploadBytes)) ?? 0
        todayTotalBytes = (try? values.decodeIfPresent(UInt64.self, forKey: .todayTotalBytes)) ?? 0
        monthDownloadBytes = (try? values.decodeIfPresent(UInt64.self, forKey: .monthDownloadBytes)) ?? 0
        monthUploadBytes = (try? values.decodeIfPresent(UInt64.self, forKey: .monthUploadBytes)) ?? 0
        monthTotalBytes = (try? values.decodeIfPresent(UInt64.self, forKey: .monthTotalBytes)) ?? 0
        dailyAverageBytes = try? values.decodeIfPresent(UInt64.self, forKey: .dailyAverageBytes)
        activeAccentHex = try? values.decodeIfPresent(String.self, forKey: .activeAccentHex)
        onlineClientCount = (try? values.decodeIfPresent(Int.self, forKey: .onlineClientCount)) ?? 0
        offlineClientCount = try? values.decodeIfPresent(Int.self, forKey: .offlineClientCount)
        pppoeUptimeSeconds = try? values.decodeIfPresent(Int.self, forKey: .pppoeUptimeSeconds)
        updatedAt = (try? values.decodeIfPresent(Date.self, forKey: .updatedAt)) ?? .distantPast
    }
}
