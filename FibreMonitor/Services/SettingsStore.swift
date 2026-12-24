import Foundation
import Security
import SwiftUI

public enum AppTheme: String, CaseIterable, Identifiable, Hashable {
    case system
    case light
    case dark

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    public var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

public enum AppAccentColor: String, CaseIterable, Identifiable, Hashable {
    case blue
    case cyan
    case green
    case purple
    case orange

    public var id: String { rawValue }
    public var title: String { rawValue.capitalized }

    public var color: Color {
        switch self {
        case .blue: .blue
        case .cyan: Color(red: 0.055, green: 0.647, blue: 0.780)
        case .green: .green
        case .purple: .purple
        case .orange: .orange
        }
    }
}

public enum AppLogoColorChoice: String, CaseIterable, Identifiable, Hashable {
    case cyan
    case sky
    case mint
    case emerald
    case indigo
    case violet
    case rose
    case amber

    public var id: String { rawValue }
    public var title: String { rawValue.capitalized }

    public func color(for scheme: ColorScheme) -> Color {
        switch (self, scheme) {
        case (.cyan, .dark): Color(red: 34.0 / 255.0, green: 211.0 / 255.0, blue: 238.0 / 255.0)
        case (.cyan, _): Color(red: 14.0 / 255.0, green: 116.0 / 255.0, blue: 144.0 / 255.0)
        case (.sky, .dark): Color(red: 56.0 / 255.0, green: 189.0 / 255.0, blue: 248.0 / 255.0)
        case (.sky, _): Color(red: 2.0 / 255.0, green: 132.0 / 255.0, blue: 199.0 / 255.0)
        case (.mint, .dark): Color(red: 45.0 / 255.0, green: 212.0 / 255.0, blue: 191.0 / 255.0)
        case (.mint, _): Color(red: 15.0 / 255.0, green: 118.0 / 255.0, blue: 110.0 / 255.0)
        case (.emerald, .dark): Color(red: 52.0 / 255.0, green: 211.0 / 255.0, blue: 153.0 / 255.0)
        case (.emerald, _): Color(red: 5.0 / 255.0, green: 150.0 / 255.0, blue: 105.0 / 255.0)
        case (.indigo, .dark): Color(red: 129.0 / 255.0, green: 140.0 / 255.0, blue: 248.0 / 255.0)
        case (.indigo, _): Color(red: 67.0 / 255.0, green: 56.0 / 255.0, blue: 202.0 / 255.0)
        case (.violet, .dark): Color(red: 167.0 / 255.0, green: 139.0 / 255.0, blue: 250.0 / 255.0)
        case (.violet, _): Color(red: 109.0 / 255.0, green: 40.0 / 255.0, blue: 217.0 / 255.0)
        case (.rose, .dark): Color(red: 251.0 / 255.0, green: 113.0 / 255.0, blue: 133.0 / 255.0)
        case (.rose, _): Color(red: 190.0 / 255.0, green: 18.0 / 255.0, blue: 60.0 / 255.0)
        case (.amber, .dark): Color(red: 251.0 / 255.0, green: 191.0 / 255.0, blue: 36.0 / 255.0)
        case (.amber, _): Color(red: 180.0 / 255.0, green: 83.0 / 255.0, blue: 9.0 / 255.0)
        }
    }

    public var accentColor: AppAccentColor {
        switch self {
        case .cyan: .cyan
        case .sky: .blue
        case .mint: .green
        case .emerald: .green
        case .indigo: .blue
        case .violet: .purple
        case .rose: .orange
        case .amber: .orange
        }
    }
}

public enum AppIconChoice: String, CaseIterable, Identifiable, Hashable {
    case launchArcs
    case monogramI
    case arcsI
    case linkRing
    case wavefrontW
    case classic

    // Keep old stored values available for migration and automatic theme matching.
    case orange
    case blue
    case purple
    case green

    public static var allCases: [AppIconChoice] {
        [.launchArcs, .monogramI, .arcsI, .linkRing, .wavefrontW, .classic]
    }

    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .launchArcs: "Prism Wave"
        case .monogramI: "Orbital Pulse"
        case .arcsI: "Fibre Bolt"
        case .linkRing: "Fibre Prism"
        case .wavefrontW: "Infinity Link"
        case .classic: "Classic"
        case .orange: "Orange"
        case .blue: "Blue"
        case .purple: "Purple"
        case .green: "Green"
        }
    }

    public var alternateIconName: String? {
        switch self {
        case .launchArcs: "AppIconLaunchArcs"
        case .monogramI: "AppIconMonogramI"
        case .arcsI: "AppIconArcsI"
        case .linkRing: "AppIconLinkRing"
        case .wavefrontW: "AppIconWavefrontW"
        case .classic: nil
        case .orange: "AppIconOrange"
        case .blue: "AppIconBlue"
        case .purple: "AppIconPurple"
        case .green: "AppIconGreen"
        }
    }

    public func alternateIconName(logoColor: AppLogoColorChoice) -> String? {
        let design = pickerEquivalent
        let prefix: String
        switch design {
        case .launchArcs: prefix = "AppIconLaunchArcs"
        case .monogramI: prefix = "AppIconMonogramI"
        case .arcsI: prefix = "AppIconArcsI"
        case .linkRing: prefix = "AppIconLinkRing"
        case .wavefrontW: prefix = "AppIconWavefrontW"
        case .classic: return nil
        case .orange, .blue, .purple, .green: return nil
        }
        return "\(prefix)\(logoColor.title)"
    }

    public var pickerEquivalent: AppIconChoice {
        switch self {
        case .orange: .monogramI
        case .blue: .arcsI
        case .purple: .linkRing
        case .green: .wavefrontW
        default: self
        }
    }

    public static func matching(_ accent: AppAccentColor) -> AppIconChoice {
        switch accent {
        case .blue: .arcsI
        case .cyan: .launchArcs
        case .green: .wavefrontW
        case .purple: .linkRing
        case .orange: .monogramI
        }
    }
}

/// Seam around Keychain password storage so unit tests can inspect per-profile accounts.
public protocol PasswordStore {
    func password(forAccount account: String) -> String?
    func setPassword(_ password: String, forAccount account: String)
    func deletePassword(forAccount account: String)
}

/// Keychain storage for router passwords, one item per profile UUID under `dev.mattdev0.fibremonitor.router`.
public final class SystemKeychainStore: PasswordStore {
    public static let defaultService = "dev.mattdev0.fibremonitor.router"
    private let service: String

    public init(service: String = defaultService) {
        self.service = service
    }

    private func query(account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }

    public func password(forAccount account: String) -> String? {
        var q = query(account: account)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public func setPassword(_ password: String, forAccount account: String) {
        SecItemDelete(query(account: account) as CFDictionary)
        guard !password.isEmpty else { return }
        var q = query(account: account)
        q[kSecValueData as String] = Data(password.utf8)
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(q as CFDictionary, nil)
    }

    public func deletePassword(forAccount account: String) {
        SecItemDelete(query(account: account) as CFDictionary)
    }
}

/// Connection profiles and preferences. Each profile's password lives in the Keychain; metadata lives in UserDefaults.
@MainActor
public final class SettingsStore: ObservableObject {
    public static let shared = SettingsStore()

    private enum Keys {
        static let profiles = "router_profiles"
        static let activeProfileId = "active_router_profile_id"
        static let profileAliases = "profile_device_aliases"
        static let theme = "app_theme"
        static let accentColor = "app_accent_color"
        static let logoColor = "app_logo_color_v1"
        // Legacy shared key; retained for migration to per-appearance preset keys.
        static let themePreset = "app_theme_palette_preset_v1"
        static let lightPreset = "app_theme_palette_light_preset_v1"
        static let darkPreset = "app_theme_palette_dark_preset_v1"
        static let lightThemePalette = "app_theme_palette_light_v1"
        static let darkThemePalette = "app_theme_palette_dark_v1"
        static let hapticLevel = "app_haptic_level_v1"
        static let liveActivityEnabled = "live_activity_enabled_v1"
        static let appIconChoice = "app_icon_choice"
        static let autoMatchAppIcon = "auto_match_app_icon"
        static let dataUsage = "data_usage_v1"
        static let sharedDailyUsage = "linkwave.daily_usage.history.v1"
        static let migrated = "v2_profiles_migrated"

        // Legacy 1.x keys
        static let legacyHost = "router_host"
        static let legacyUsername = "router_username"
        static let legacyAliases = "device_aliases"
        static let legacyKeychainAccount = "router"
    }

    private let defaults: UserDefaults
    private let sharedDefaults: UserDefaults
    private let passwordStore: PasswordStore
    /// Decides which day is today. Tests replace it to pass midnight.
    private let now: () -> Date
    private var usageByProfile: [String: ProfileUsage] = [:]
    private var isApplyingBatchUpdate = false

    @Published public private(set) var profiles: [RouterProfile] = []
    /// Publishes in-app credential writes, including Keychain updates, to the shared router model.
    @Published public private(set) var routerCredentialsRevision: UInt64 = 0
    @Published public var activeProfileId: UUID? {
        didSet {
            saveActiveProfileId()
            refreshDataUsageSummary()
        }
    }
    @Published public var theme: AppTheme {
        didSet { defaults.set(theme.rawValue, forKey: Keys.theme) }
    }
    @Published public var logoColor: AppLogoColorChoice {
        didSet { defaults.set(logoColor.rawValue, forKey: Keys.logoColor) }
    }
    @Published public var accentColor: AppAccentColor {
        didSet { defaults.set(accentColor.rawValue, forKey: Keys.accentColor) }
    }
    @Published public var lightPreset: AppThemePreset? {
        didSet { defaults.set(lightPreset?.rawValue ?? "custom", forKey: Keys.lightPreset) }
    }
    @Published public var darkPreset: AppThemePreset? {
        didSet { defaults.set(darkPreset?.rawValue ?? "custom", forKey: Keys.darkPreset) }
    }
    @Published public var lightThemePalette: ThemePalette {
        didSet { saveThemePalette(lightThemePalette, forKey: Keys.lightThemePalette) }
    }
    @Published public var darkThemePalette: ThemePalette {
        didSet { saveThemePalette(darkThemePalette, forKey: Keys.darkThemePalette) }
    }
    @Published public var hapticLevel: HapticLevel {
        didSet { defaults.set(hapticLevel.rawValue, forKey: Keys.hapticLevel) }
    }
    @Published public var liveActivityEnabled: Bool {
        didSet { defaults.set(liveActivityEnabled, forKey: Keys.liveActivityEnabled) }
    }
    @Published public var appIconChoice: AppIconChoice {
        didSet { defaults.set(appIconChoice.rawValue, forKey: Keys.appIconChoice) }
    }
    @Published public var autoMatchAppIconToAccentColor: Bool {
        didSet { defaults.set(autoMatchAppIconToAccentColor, forKey: Keys.autoMatchAppIcon) }
    }
    @Published public private(set) var dataUsageSummary = DataUsageSummary()
    /// Changes only when daily history changes; chart views can observe this small token
    /// without comparing the full history array during each scrub update.
    public private(set) var usageHistoryRevision = 0
    @Published public private(set) var profileAliases: [String: [String: String]] = [:]

    private struct ProfileUsage: Codable {
        struct Day: Codable {
            var downloadBytes: UInt64 = 0
            var uploadBytes: UInt64 = 0

            init(downloadBytes: UInt64 = 0, uploadBytes: UInt64 = 0) {
                self.downloadBytes = downloadBytes
                self.uploadBytes = uploadBytes
            }

            private enum CodingKeys: String, CodingKey { case downloadBytes, uploadBytes }

            init(from decoder: Decoder) throws {
                let values = try decoder.container(keyedBy: CodingKeys.self)
                downloadBytes = (try? values.decodeIfPresent(UInt64.self, forKey: .downloadBytes)) ?? 0
                uploadBytes = (try? values.decodeIfPresent(UInt64.self, forKey: .uploadBytes)) ?? 0
            }

            mutating func add(_ other: Day) {
                downloadBytes = downloadBytes.clampedSum(other.downloadBytes)
                uploadBytes = uploadBytes.clampedSum(other.uploadBytes)
            }

            func subtracting(_ other: Day) -> Day {
                Day(
                    downloadBytes: downloadBytes - min(downloadBytes, other.downloadBytes),
                    uploadBytes: uploadBytes - min(uploadBytes, other.uploadBytes)
                )
            }
        }

        /// A counter the router stopped reporting, kept so that its next reading can continue from here.
        struct PausedCounter: Codable {
            var download: UInt64
            var upload: UInt64
            var source: TrafficCounterSource?
            var interface: String?
            var sampledAt: Date?
            /// Usage recorded since from counters of the same traffic, which this one has counted as well.
            var usageSince = Day()
            /// Days those counters marked partial, which the next reading of this one completes.
            var incompleteDayKeys: [String] = []

            /// WAN connections count separately, while the GPON counter covers all of them.
            func sharesTraffic(with source: TrafficCounterSource?, interface: String?) -> Bool {
                self.source == .gponOptic64 || source == .gponOptic64 || self.interface == interface
            }
        }

        var lastDownloadCounter: UInt64?
        var lastUploadCounter: UInt64?
        var lastCounterSource: TrafficCounterSource?
        var lastCounterInterface: String?
        var pausedCounter: PausedCounter?
        var totalDownloadBytes: UInt64 = 0
        var totalUploadBytes: UInt64 = 0
        var days: [String: Day] = [:]
        var chartStartDayKey: String?
        // Optional so data saved by earlier versions still decodes.
        var lastCounterSampleAt: Date?
        var lastSuccessfulSyncAt: Date?
        var observedDayKeys: [String]?
        var incompleteDayKeys: [String]?
        var partialTrackingVersion: Int?
        var lastConnectionObservationAt: Date?
        var connectionInterruptions: [ConnectionInterruption]?

        init() { }

        private enum CodingKeys: String, CodingKey {
            case lastDownloadCounter, lastUploadCounter, lastCounterSource, lastCounterInterface, pausedCounter
            case totalDownloadBytes, totalUploadBytes, days
            case chartStartDayKey, lastCounterSampleAt, lastSuccessfulSyncAt, observedDayKeys
            case incompleteDayKeys, partialTrackingVersion, lastConnectionObservationAt, connectionInterruptions
        }

        init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            lastDownloadCounter = try? values.decodeIfPresent(UInt64.self, forKey: .lastDownloadCounter)
            lastUploadCounter = try? values.decodeIfPresent(UInt64.self, forKey: .lastUploadCounter)
            lastCounterSource = try? values.decodeIfPresent(TrafficCounterSource.self, forKey: .lastCounterSource)
            lastCounterInterface = try? values.decodeIfPresent(String.self, forKey: .lastCounterInterface)
            pausedCounter = try? values.decodeIfPresent(PausedCounter.self, forKey: .pausedCounter)
            totalDownloadBytes = (try? values.decodeIfPresent(UInt64.self, forKey: .totalDownloadBytes)) ?? 0
            totalUploadBytes = (try? values.decodeIfPresent(UInt64.self, forKey: .totalUploadBytes)) ?? 0
            days = (try? values.decodeIfPresent([String: Day].self, forKey: .days)) ?? [:]
            chartStartDayKey = try? values.decodeIfPresent(String.self, forKey: .chartStartDayKey)
            lastCounterSampleAt = try? values.decodeIfPresent(Date.self, forKey: .lastCounterSampleAt)
            lastSuccessfulSyncAt = try? values.decodeIfPresent(Date.self, forKey: .lastSuccessfulSyncAt)
            observedDayKeys = try? values.decodeIfPresent([String].self, forKey: .observedDayKeys)
            incompleteDayKeys = try? values.decodeIfPresent([String].self, forKey: .incompleteDayKeys)
            partialTrackingVersion = try? values.decodeIfPresent(Int.self, forKey: .partialTrackingVersion)
            lastConnectionObservationAt = try? values.decodeIfPresent(Date.self, forKey: .lastConnectionObservationAt)
            connectionInterruptions = try? values.decodeIfPresent([ConnectionInterruption].self, forKey: .connectionInterruptions)
        }

        /// Whether a reading comes from the counter that the last one came from.
        func isCurrentCounter(source: TrafficCounterSource?, interface: String?) -> Bool {
            // Each WAN connection counts separately.
            guard lastCounterInterface == interface else { return false }
            guard let source else { return true }
            // Older versions didn't save the source. They read the WAN page, so only the GPON counter is new.
            guard let lastCounterSource else { return source != .gponOptic64 }
            return source == lastCounterSource
        }

        /// Switches to the counter the router reports now, and returns it if it was paused. The one used until now
        /// is paused in turn. Only one is kept, and a 64-bit counter comes first because 32-bit ones wrap unseen.
        mutating func switchCounter(to source: TrafficCounterSource?, interface: String?) -> PausedCounter? {
            var others: [PausedCounter] = []
            if let download = lastDownloadCounter, let upload = lastUploadCounter {
                others.append(PausedCounter(
                    download: download,
                    upload: upload,
                    source: lastCounterSource,
                    interface: lastCounterInterface,
                    sampledAt: lastCounterSampleAt
                ))
            }
            var resumed: PausedCounter?
            if let pausedCounter {
                if pausedCounter.source == source, pausedCounter.interface == interface {
                    resumed = pausedCounter
                } else {
                    others.append(pausedCounter)
                }
            }
            pausedCounter = others.first { $0.source?.is64Bit == true }
                ?? (source?.is64Bit == true ? nil : others.first)
            lastDownloadCounter = resumed?.download
            lastUploadCounter = resumed?.upload
            lastCounterSampleAt = resumed?.sampledAt
            return resumed
        }
    }

    /// What a reading says about the usage since the last one from the same counter.
    private enum CounterReading {
        case usage(ProfileUsage.Day, didRestart: Bool)
        /// Older than the last reading, which still stands.
        case outdated
        /// Not comparable with the last reading. Usage counts from here.
        case baseline
    }

    private struct SharedDailyUsageHistory: Codable {
        struct Day: Codable {
            var downloadBytes: UInt64
            var uploadBytes: UInt64

            init(downloadBytes: UInt64, uploadBytes: UInt64) {
                self.downloadBytes = downloadBytes
                self.uploadBytes = uploadBytes
            }

            private enum CodingKeys: String, CodingKey { case downloadBytes, uploadBytes }

            init(from decoder: Decoder) throws {
                let values = try decoder.container(keyedBy: CodingKeys.self)
                downloadBytes = (try? values.decodeIfPresent(UInt64.self, forKey: .downloadBytes)) ?? 0
                uploadBytes = (try? values.decodeIfPresent(UInt64.self, forKey: .uploadBytes)) ?? 0
            }
        }

        struct Profile: Codable {
            var chartStartDayKey: String?
            var days: [String: Day]

            init(chartStartDayKey: String?, days: [String: Day]) {
                self.chartStartDayKey = chartStartDayKey
                self.days = days
            }

            private enum CodingKeys: String, CodingKey { case chartStartDayKey, days }

            init(from decoder: Decoder) throws {
                let values = try decoder.container(keyedBy: CodingKeys.self)
                chartStartDayKey = try? values.decodeIfPresent(String.self, forKey: .chartStartDayKey)
                days = (try? values.decodeIfPresent([String: Day].self, forKey: .days)) ?? [:]
            }
        }

        var profiles: [String: Profile]

        init(profiles: [String: Profile]) {
            self.profiles = profiles
        }

        private enum CodingKeys: String, CodingKey { case profiles }

        init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            profiles = (try? values.decodeIfPresent([String: Profile].self, forKey: .profiles)) ?? [:]
        }
    }

    public init(
        defaults: UserDefaults = .standard,
        passwordStore: PasswordStore = SystemKeychainStore(),
        sharedDefaults: UserDefaults? = nil,
        now: @escaping () -> Date = { Date() }
    ) {
        self.now = now
        self.defaults = defaults
        if let sharedDefaults {
            self.sharedDefaults = sharedDefaults
        } else if defaults === UserDefaults.standard {
            self.sharedDefaults = UserDefaults(suiteName: AppGroupResolver.resolve()) ?? defaults
        } else {
            self.sharedDefaults = defaults
        }
        self.passwordStore = passwordStore

        self.theme = AppTheme(rawValue: defaults.string(forKey: Keys.theme) ?? "") ?? .system
        let accentColor = AppAccentColor(rawValue: defaults.string(forKey: Keys.accentColor) ?? "") ?? .cyan
        self.accentColor = accentColor
        let logoColor = AppLogoColorChoice(rawValue: defaults.string(forKey: Keys.logoColor) ?? "") ?? .cyan
        self.logoColor = logoColor
        let autoMatchAppIcon = defaults.object(forKey: Keys.autoMatchAppIcon) as? Bool ?? true
        self.autoMatchAppIconToAccentColor = autoMatchAppIcon
        let savedIcon = AppIconChoice(rawValue: defaults.string(forKey: Keys.appIconChoice) ?? "") ?? .classic
        self.appIconChoice = savedIcon.pickerEquivalent
        let savedPresetKey = defaults.string(forKey: Keys.themePreset)
        let preset = savedPresetKey.flatMap(AppThemePreset.init(rawValue:)) ?? .linkWaveDefault
        let savedLightPalette = Self.loadThemePalette(forKey: Keys.lightThemePalette, from: defaults)
        let savedDarkPalette = Self.loadThemePalette(forKey: Keys.darkThemePalette, from: defaults)
        let oldAccentWasSaved = defaults.string(forKey: Keys.accentColor) != nil
        let isLegacyCustomPalette = savedPresetKey == "custom"
            || (savedPresetKey == nil && (savedLightPalette != nil || savedDarkPalette != nil || oldAccentWasSaved))
        let legacyFallbackPreset = isLegacyCustomPalette ? nil : preset
        self.lightPreset = Self.loadThemePreset(
            forKey: Keys.lightPreset,
            from: defaults,
            legacyFallback: legacyFallbackPreset
        )
        self.darkPreset = Self.loadThemePreset(
            forKey: Keys.darkPreset,
            from: defaults,
            legacyFallback: legacyFallbackPreset
        )
        var lightPalette = savedLightPalette ?? preset.lightPalette
        var darkPalette = savedDarkPalette ?? preset.darkPalette
        if oldAccentWasSaved && savedPresetKey == nil && savedLightPalette == nil {
            lightPalette.accent = CodableColor(color: accentColor.color)
        }
        if oldAccentWasSaved && savedPresetKey == nil && savedDarkPalette == nil {
            darkPalette.accent = CodableColor(color: accentColor.color)
        }
        self.lightThemePalette = lightPalette
        self.darkThemePalette = darkPalette
        defaults.set(logoColor.rawValue, forKey: Keys.logoColor)
        self.hapticLevel = HapticLevel(rawValue: defaults.string(forKey: Keys.hapticLevel) ?? "") ?? .light
        self.liveActivityEnabled = defaults.object(forKey: Keys.liveActivityEnabled) as? Bool ?? false
        if let data = defaults.data(forKey: Keys.dataUsage),
           let decoded = try? JSONDecoder().decode([String: ProfileUsage].self, from: data) {
            self.usageByProfile = decoded
        }
        mergeSharedDailyUsageHistory()

        if defaults.bool(forKey: Keys.migrated) || defaults.data(forKey: Keys.profiles) != nil {
            if let data = defaults.data(forKey: Keys.profiles),
               let decoded = try? JSONDecoder().decode([RouterProfile].self, from: data) {
                self.profiles = decoded
            }
            self.profileAliases = defaults.dictionary(forKey: Keys.profileAliases) as? [String: [String: String]] ?? [:]
            if let idStr = defaults.string(forKey: Keys.activeProfileId),
               let uuid = UUID(uuidString: idStr),
               profiles.contains(where: { $0.id == uuid }) {
                self.activeProfileId = uuid
            } else {
                self.activeProfileId = profiles.first?.id
            }
        } else {
            migrateFromV1()
        }
        refreshDataUsageSummary()
    }

    public var activeProfile: RouterProfile? {
        if let activeProfileId, let match = profiles.first(where: { $0.id == activeProfileId }) {
            return match
        }
        return profiles.first
    }

    public var host: String { activeProfile?.host ?? "" }
    public var username: String { activeProfile?.username ?? "root" }

    public var password: String {
        guard let id = activeProfile?.id else { return "" }
        return password(for: id)
    }

    public var isConfigured: Bool {
        activeProfile != nil && !host.trimmingCharacters(in: .whitespaces).isEmpty && !password.isEmpty
    }

    public var connectionHistory: [ConnectionInterruption] {
        guard let profileId = activeProfile?.id,
              let events = usageByProfile[profileId.uuidString]?.connectionInterruptions else { return [] }
        return events.sorted { $0.startedAt > $1.startedAt }
    }

    public var hasActiveProfileStatistics: Bool {
        guard let id = activeProfile?.id else { return false }
        return hasStatistics(for: id)
    }

    public func hasStatistics(for profileId: UUID) -> Bool {
        guard let usage = usageByProfile[profileId.uuidString] else { return false }
        if usage.totalDownloadBytes > 0 || usage.totalUploadBytes > 0 { return true }
        if usage.days.values.contains(where: { $0.downloadBytes > 0 || $0.uploadBytes > 0 }) { return true }
        if !(usage.connectionInterruptions ?? []).isEmpty { return true }
        return false
    }

    public var credentials: HuaweiOntClient.Credentials {
        .init(
            host: host.trimmingCharacters(in: .whitespaces),
            username: username.trimmingCharacters(in: .whitespaces),
            password: password
        )
    }

    public func themePalette(for scheme: ColorScheme) -> ThemePalette {
        var palette = scheme == .dark ? darkThemePalette : lightThemePalette
        guard scheme == .light, activePreset(for: scheme) != nil else { return palette }

        // Built-in Light presets use a shared high-contrast ink scale; custom palettes keep
        // the exact text colors selected by the user.
        palette.textPrimary = CodableColor(red: 0.0431, green: 0.0706, blue: 0.1255)
        palette.textSecondary = CodableColor(red: 0.2784, green: 0.3333, blue: 0.4118)
        palette.textTertiary = CodableColor(red: 0.3922, green: 0.4549, blue: 0.5451)
        return palette
    }

    public func setLogoColor(_ choice: AppLogoColorChoice) {
        guard logoColor != choice else { return }
        withAnimation(.easeInOut(duration: 0.25)) {
            logoColor = choice
        }
    }

    public func activePreset(for scheme: ColorScheme) -> AppThemePreset? {
        scheme == .dark ? darkPreset : lightPreset
    }

    public func setThemeColor(
        _ color: Color,
        for keyPath: WritableKeyPath<ThemePalette, CodableColor>,
        scheme: ColorScheme
    ) {
        guard !isApplyingBatchUpdate else { return }
        var palette = themePalette(for: scheme)
        palette[keyPath: keyPath] = CodableColor(color: color)
        if scheme == .dark {
            darkThemePalette = palette
        } else {
            lightThemePalette = palette
        }

        if scheme == .dark {
            darkPreset = nil
        } else {
            lightPreset = nil
        }
        if keyPath == \ThemePalette.accent {
            accentColor = AppAccentColor.closest(to: color)
            if autoMatchAppIconToAccentColor {
                if scheme == .dark {
                    var light = lightThemePalette
                    light.accent = CodableColor(color: color)
                    lightThemePalette = light
                    lightPreset = nil
                } else {
                    var dark = darkThemePalette
                    dark.accent = CodableColor(color: color)
                    darkThemePalette = dark
                    darkPreset = nil
                }
            }
        }
    }

    public func setAutoMatchAccentTheme(_ enabled: Bool, sourceScheme: ColorScheme) {
        guard autoMatchAppIconToAccentColor != enabled else { return }
        autoMatchAppIconToAccentColor = enabled
        guard enabled else { return }

        let sourceAccent = themePalette(for: sourceScheme).accent
        if sourceScheme == .dark {
            var light = lightThemePalette
            light.accent = sourceAccent
            lightThemePalette = light
            lightPreset = nil
        } else {
            var dark = darkThemePalette
            dark.accent = sourceAccent
            darkThemePalette = dark
            darkPreset = nil
        }
        accentColor = AppAccentColor.closest(to: sourceAccent.color)
    }

    public func applyThemePreset(_ preset: AppThemePreset, for scheme: ColorScheme) {
        isApplyingBatchUpdate = true
        withAnimation(.easeInOut(duration: 0.25)) {
            let activePalette = scheme == .dark ? preset.darkPalette : preset.lightPalette
            if scheme == .dark {
                darkThemePalette = activePalette
                darkPreset = preset
            } else {
                lightThemePalette = activePalette
                lightPreset = preset
            }
            accentColor = AppAccentColor.closest(to: activePalette.accent.color)
            if autoMatchAppIconToAccentColor {
                if scheme == .dark {
                    var light = lightThemePalette
                    light.accent = activePalette.accent
                    lightThemePalette = light
                    lightPreset = nil
                } else {
                    var dark = darkThemePalette
                    dark.accent = activePalette.accent
                    darkThemePalette = dark
                    darkPreset = nil
                }
            }
        }
        isApplyingBatchUpdate = false
    }

    public func resetLightTheme() {
        isApplyingBatchUpdate = true
        withAnimation(.easeInOut(duration: 0.25)) {
            lightThemePalette = AppThemePreset.linkWaveDefault.lightPalette
            lightPreset = .linkWaveDefault
            accentColor = AppAccentColor.closest(to: lightThemePalette.accent.color)
        }
        isApplyingBatchUpdate = false
    }

    public func resetDarkTheme() {
        isApplyingBatchUpdate = true
        withAnimation(.easeInOut(duration: 0.25)) {
            darkThemePalette = AppThemePreset.linkWaveDefault.darkPalette
            darkPreset = .linkWaveDefault
            accentColor = AppAccentColor.closest(to: darkThemePalette.accent.color)
        }
        isApplyingBatchUpdate = false
    }

    public func resetEverything() {
        isApplyingBatchUpdate = true
        withAnimation(.easeInOut(duration: 0.25)) {
            logoColor = .cyan
            lightThemePalette = AppThemePreset.linkWaveDefault.lightPalette
            darkThemePalette = AppThemePreset.linkWaveDefault.darkPalette
            lightPreset = .linkWaveDefault
            darkPreset = .linkWaveDefault
            accentColor = AppAccentColor.closest(to: AppThemePreset.linkWaveDefault.lightPalette.accent.color)
            hapticLevel = .light
        }
        isApplyingBatchUpdate = false
    }

    private func saveThemePalette(_ palette: ThemePalette, forKey key: String) {
        guard let data = try? JSONEncoder().encode(palette) else { return }
        defaults.set(data, forKey: key)
    }

    private static func loadThemePalette(forKey key: String, from defaults: UserDefaults) -> ThemePalette? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(ThemePalette.self, from: data)
    }

    private static func loadThemePreset(
        forKey key: String,
        from defaults: UserDefaults,
        legacyFallback: AppThemePreset?
    ) -> AppThemePreset? {
        guard let savedValue = defaults.string(forKey: key) else { return legacyFallback }
        guard savedValue != "custom" else { return nil }
        return AppThemePreset(rawValue: savedValue)
    }

    public func password(for profileId: UUID) -> String {
        passwordStore.password(forAccount: profileId.uuidString) ?? ""
    }

    public func setPassword(_ password: String, for profileId: UUID) {
        passwordStore.setPassword(password, forAccount: profileId.uuidString)
        if activeProfileId == profileId { routerCredentialsRevision &+= 1 }
        objectWillChange.send()
    }

    // MARK: Profile management

    @discardableResult
    public func addProfile(_ profile: RouterProfile, password: String, select: Bool = true) -> RouterProfile {
        var item = profile
        item.name = Self.cleanName(item.name, fallbackHost: item.host)
        item.host = item.host.trimmingCharacters(in: .whitespaces)
        item.username = Self.cleanUsername(item.username)
        if select { item.lastUsed = Date() }

        profiles.append(item)
        setPassword(password, for: item.id)
        if select || activeProfileId == nil {
            activeProfileId = item.id
        }
        saveProfiles()
        return item
    }

    public func updateProfile(_ profile: RouterProfile, password: String? = nil) {
        guard let index = profiles.firstIndex(where: { $0.id == profile.id }) else { return }
        let previousHost = profiles[index].host.trimmingCharacters(in: .whitespaces).lowercased()
        var updated = profile
        updated.name = Self.cleanName(updated.name, fallbackHost: updated.host)
        let routerName = updated.routerName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        updated.routerName = routerName.isEmpty ? nil : routerName
        updated.host = updated.host.trimmingCharacters(in: .whitespaces)
        updated.username = Self.cleanUsername(updated.username)
        profiles[index] = updated
        if updated.host.lowercased() != previousHost,
           var usage = usageByProfile[updated.id.uuidString] {
            // Re-baseline cumulative counters when pointing the profile at a different router host.
            usage.lastDownloadCounter = nil
            usage.lastUploadCounter = nil
            usage.lastCounterSource = nil
            usage.lastCounterInterface = nil
            usage.pausedCounter = nil
            usageByProfile[updated.id.uuidString] = usage
            saveUsage()
        }
        if let password {
            setPassword(password, for: updated.id)
        } else if activeProfileId == updated.id {
            routerCredentialsRevision &+= 1
        }
        saveProfiles()
    }

    public func updateProfileNames(id: UUID, profileName: String, routerName: String) {
        guard let index = profiles.firstIndex(where: { $0.id == id }) else { return }
        profiles[index].name = Self.cleanName(profileName, fallbackHost: profiles[index].host)
        let trimmedRouterName = routerName.trimmingCharacters(in: .whitespacesAndNewlines)
        profiles[index].routerName = trimmedRouterName.isEmpty ? nil : trimmedRouterName
        saveProfiles()
        RouterSnapshotCache.updateRouterName(profiles[index].routerDisplayName, forProfileID: id.uuidString)
    }

    public func deleteProfile(_ id: UUID) {
        profiles.removeAll { $0.id == id }
        passwordStore.deletePassword(forAccount: id.uuidString)
        usageByProfile.removeValue(forKey: id.uuidString)
        saveUsage()
        profileAliases.removeValue(forKey: id.uuidString)
        saveAliases()
        RouterSnapshotCache.clear(ifMatchingProfileID: id.uuidString)
        if activeProfileId == id {
            activeProfileId = profiles.first?.id
        }
        saveProfiles()
    }

    public func moveProfiles(fromOffsets source: IndexSet, toOffset destination: Int) {
        profiles.move(fromOffsets: source, toOffset: destination)
        saveProfiles()
    }

    public func selectProfile(_ id: UUID) {
        guard let index = profiles.firstIndex(where: { $0.id == id }) else { return }
        profiles[index].lastUsed = Date()
        activeProfileId = id
        saveProfiles()
        refreshDataUsageSummary()
    }

    public func lastTrafficSampleDate(for profileId: UUID) -> Date? {
        usageByProfile[profileId.uuidString]?.lastCounterSampleAt
    }

    /// Records cumulative WAN/GPON counters. The router doesn't say when the bytes since the last reading were
    /// used, so the days in between share them by time.
    public func recordTrafficCounters(
        download: UInt64,
        upload: UInt64,
        source: TrafficCounterSource? = nil,
        interface: String? = nil,
        for profileId: UUID,
        at date: Date = Date()
    ) {
        let key = profileId.uuidString
        var usage = usageByProfile[key] ?? ProfileUsage()
        let observedDays = Set(usage.observedDayKeys ?? Array(usage.days.keys))
        let markedDays = Set(usage.incompleteDayKeys ?? [])
        var incompleteDays = markedDays
        let lastReadingAt = usage.lastCounterSampleAt ?? date
        let daysSinceReading = UsageCalendarDay.keys(from: lastReadingAt, to: date)

        var resumed: ProfileUsage.PausedCounter?
        if !usage.isCurrentCounter(source: source, interface: interface) {
            resumed = usage.switchCounter(to: source, interface: interface)
        }
        usage.lastCounterSource = source ?? usage.lastCounterSource
        usage.lastCounterInterface = interface

        let gap = usage.lastCounterSampleAt.map { date.timeIntervalSince($0) }
        var new = ProfileUsage.Day()
        switch Self.compare(download: download, upload: upload, with: usage, gap: gap) {
        case .outdated:
            refreshDataUsageSummary()
            return
        case .baseline:
            // This doesn't reveal earlier traffic, so the days since the last reading miss some.
            incompleteDays.formUnion(daysSinceReading)
        case let .usage(counted, didRestart):
            new = counted.subtracting(resumed?.usageSince ?? ProfileUsage.Day())
            usage.totalDownloadBytes = usage.totalDownloadBytes.clampedSum(new.downloadBytes)
            usage.totalUploadBytes = usage.totalUploadBytes.clampedSum(new.uploadBytes)
            let start = usage.lastCounterSampleAt ?? date
            let downloads = UsageCalendarDay.split(new.downloadBytes, from: start, to: date)
            let uploads = UsageCalendarDay.split(new.uploadBytes, from: start, to: date)
            for (download, upload) in zip(downloads, uploads) {
                usage.days[download.key, default: ProfileUsage.Day()].add(
                    ProfileUsage.Day(downloadBytes: download.bytes, uploadBytes: upload.bytes)
                )
            }

            if !didRestart, let resumed { incompleteDays.subtract(resumed.incompleteDayKeys) }
            // Days without a reading of their own only have an estimate.
            let daysBetween = downloads.map(\.key).dropFirst().dropLast()
            incompleteDays.formUnion(daysBetween.filter { !observedDays.contains($0) })
            // The split is too rough after 48 hours. A 32-bit counter can wrap unseen in much less: at 10 GB a day,
            // a normal amount for a home, its 4.29 GB last about 10 hours.
            let longestGap: TimeInterval = usage.lastCounterSource == .wan32 ? 12 * 60 * 60 : 48 * 60 * 60
            if didRestart || date.timeIntervalSince(lastReadingAt) > longestGap {
                incompleteDays.formUnion(daysSinceReading)
            }
        }

        let dayKey = Self.dayKey(for: date)
        if usage.chartStartDayKey == nil {
            usage.chartStartDayKey = usage.days.keys.min() ?? observedDays.min() ?? dayKey
        }
        usage.lastDownloadCounter = download
        usage.lastUploadCounter = upload
        usage.lastCounterSampleAt = date
        usage.observedDayKeys = observedDays.union([dayKey]).sorted()
        usage.incompleteDayKeys = incompleteDays.sorted()
        if usage.pausedCounter?.sharesTraffic(with: usage.lastCounterSource, interface: interface) == true {
            usage.pausedCounter?.usageSince.add(new)
            usage.pausedCounter?.incompleteDayKeys += incompleteDays.subtracting(markedDays).sorted()
        }
        usage.partialTrackingVersion = 2

        usageByProfile[key] = usage
        saveUsage()
        refreshDataUsageSummary()
    }

    public func recordSuccessfulSync(for profileId: UUID, at date: Date = Date()) {
        var usage = usageByProfile[profileId.uuidString] ?? ProfileUsage()
        if let lastSync = usage.lastSuccessfulSyncAt, date.timeIntervalSince(lastSync) < 60 {
            return
        }
        usage.lastSuccessfulSyncAt = date
        usageByProfile[profileId.uuidString] = usage
        saveUsage()
        refreshDataUsageSummary()
    }

    /// Saves observed router reachability transitions. Call only while the app is actively syncing.
    public func recordConnectionObservation(
        isReachable: Bool,
        for profileId: UUID,
        at date: Date = Date(),
        interruptionStartedAt: Date? = nil
    ) {
        var usage = usageByProfile[profileId.uuidString] ?? ProfileUsage()
        var events = usage.connectionInterruptions ?? []

        if isReachable {
            guard let index = events.lastIndex(where: { $0.restoredAt == nil }) else { return }
            let observationGap = usage.lastConnectionObservationAt.map { date.timeIntervalSince($0) } ?? .infinity
            events[index].restoredAt = date
            if observationGap <= 60 {
                events[index].observedDurationSeconds = max(0, date.timeIntervalSince(events[index].startedAt))
            }
        } else if events.contains(where: { $0.restoredAt == nil }) {
            if let lastObservation = usage.lastConnectionObservationAt,
               date.timeIntervalSince(lastObservation) < 30 {
                return
            }
        } else {
            events.append(ConnectionInterruption(startedAt: interruptionStartedAt ?? date))
        }

        usage.lastConnectionObservationAt = date
        usage.connectionInterruptions = Array(events.suffix(100))
        usageByProfile[profileId.uuidString] = usage
        saveUsage()
        refreshDataUsageSummary()
    }

    /// Clears persisted daily, monthly, and all-time traffic totals and connection interruption
    /// logs for the given profile while preserving its validation timestamp and any fresh WAN
    /// counter baseline so subsequent live polls only count post-reset traffic.
    public func resetUsageStatistics(for profileId: UUID, at date: Date = Date()) {
        let key = profileId.uuidString
        let existing = usageByProfile[key]
        var reset = ProfileUsage()
        reset.lastSuccessfulSyncAt = existing?.lastSuccessfulSyncAt
        reset.partialTrackingVersion = 2

        let todayKey = Self.dayKey(for: date)
        reset.chartStartDayKey = todayKey

        if let existing,
           let lastDown = existing.lastDownloadCounter,
           let lastUp = existing.lastUploadCounter,
           let sampleAt = existing.lastCounterSampleAt,
           date >= sampleAt,
           date.timeIntervalSince(sampleAt) <= 60 {
            reset.lastDownloadCounter = lastDown
            reset.lastUploadCounter = lastUp
            reset.lastCounterSource = existing.lastCounterSource
            reset.lastCounterInterface = existing.lastCounterInterface
            reset.lastCounterSampleAt = date
            reset.observedDayKeys = [todayKey]
            reset.incompleteDayKeys = [todayKey]
        }

        usageByProfile[key] = reset
        saveUsage()
        if activeProfile?.id == profileId {
            let previousRevision = usageHistoryRevision
            refreshDataUsageSummary()
            if usageHistoryRevision == previousRevision {
                usageHistoryRevision &+= 1
            }
        }
    }

    private func refreshDataUsageSummary() {
        guard let profileId = activeProfile?.id else {
            if !dataUsageSummary.historicalDailyHistory.isEmpty {
                usageHistoryRevision &+= 1
            }
            dataUsageSummary = DataUsageSummary()
            return
        }

        let profileKey = profileId.uuidString
        var usage = usageByProfile[profileKey] ?? ProfileUsage()
        let now = self.now()
        let todayKey = Self.dayKey(for: now)
        let monthPrefix = String(todayKey.prefix(7))
        let monthDays = usage.days.filter { $0.key.hasPrefix(monthPrefix) }.values
        var incompleteDays = Set(usage.incompleteDayKeys ?? [])
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        var anchorChanged = false
        // Version 1 mixed first-day, counter-reset, and >=36-hour gap reasons in one set. Since
        // it did not retain the reason for each marker, discard ambiguous old markers except the
        // known first baseline day. New counter resets and >48-hour gaps are recorded precisely.
        if (usage.partialTrackingVersion ?? 0) < 2 {
            let firstTrackingDay = usage.observedDayKeys?.min() ?? usage.days.keys.min()
            incompleteDays = Set(incompleteDays.filter { $0 == firstTrackingDay })
            usage.incompleteDayKeys = incompleteDays.sorted()
            usage.partialTrackingVersion = 2
            anchorChanged = true
        }
        if usage.chartStartDayKey == nil {
            usage.chartStartDayKey = usage.days.keys.min()
                ?? usage.observedDayKeys?.min()
                ?? todayKey
            anchorChanged = true
        }

        var chartStart: Date
        if let storedChartStart = usage.chartStartDayKey.flatMap(Self.date(fromDayKey:)) {
            chartStart = storedChartStart
        } else {
            chartStart = today
            if usage.chartStartDayKey != todayKey {
                usage.chartStartDayKey = todayKey
                anchorChanged = true
            }
        }
        let elapsedDays = calendar.dateComponents([.day], from: chartStart, to: today).day ?? 0
        if elapsedDays >= 7 {
            let elapsedWindows = elapsedDays / 7
            chartStart = calendar.date(byAdding: .day, value: elapsedWindows * 7, to: chartStart) ?? today
            usage.chartStartDayKey = Self.dayKey(for: chartStart)
            anchorChanged = true
        }

        if anchorChanged {
            usageByProfile[profileKey] = usage
            saveUsage()
        }

        let history = (0..<7).compactMap { offset -> DailyUsagePoint? in
            guard let date = calendar.date(byAdding: .day, value: offset, to: chartStart) else { return nil }
            let key = Self.dayKey(for: date)
            let day = usage.days[key] ?? ProfileUsage.Day()
            let hasRecordedBytes = day.downloadBytes > 0 || day.uploadBytes > 0
            let hasUsableReading = date <= today && hasRecordedBytes
            return DailyUsagePoint(
                date: date,
                label: date.formatted(.dateTime.month(.abbreviated).day()),
                downloadBytes: hasUsableReading ? day.downloadBytes : nil,
                uploadBytes: hasUsableReading ? day.uploadBytes : nil,
                isPartial: hasUsableReading && (incompleteDays.contains(key) || key == todayKey)
            )
        }
        let historicalDayKeys = Set(usage.days.keys).union(usage.observedDayKeys ?? [])
        let historicalHistory = historicalDayKeys.sorted().compactMap { key -> DailyUsagePoint? in
            guard let date = Self.date(fromDayKey: key), date <= today else { return nil }
            let hasSavedCounters = usage.days[key] != nil
            let day = usage.days[key] ?? ProfileUsage.Day()
            return DailyUsagePoint(
                date: date,
                label: date.formatted(.dateTime.day()),
                downloadBytes: hasSavedCounters ? day.downloadBytes : nil,
                uploadBytes: hasSavedCounters ? day.uploadBytes : nil,
                isPartial: hasSavedCounters && (incompleteDays.contains(key) || key == todayKey)
            )
        }
        let nextSummary = DataUsageSummary(
            todayDownloadBytes: usage.days[todayKey]?.downloadBytes ?? 0,
            todayUploadBytes: usage.days[todayKey]?.uploadBytes ?? 0,
            monthDownloadBytes: monthDays.reduce(0) { sum, day in
                let result = sum.addingReportingOverflow(day.downloadBytes)
                return result.overflow ? UInt64.max : result.partialValue
            },
            monthUploadBytes: monthDays.reduce(0) { sum, day in
                let result = sum.addingReportingOverflow(day.uploadBytes)
                return result.overflow ? UInt64.max : result.partialValue
            },
            totalDownloadBytes: usage.totalDownloadBytes,
            totalUploadBytes: usage.totalUploadBytes,
            lastSuccessfulSyncAt: usage.lastSuccessfulSyncAt,
            missingHistoryDayCount: history.filter { $0.date <= today && $0.totalBytes == nil }.count,
            dailyHistory: history,
            historicalDailyHistory: historicalHistory
        )
        if historicalHistory != dataUsageSummary.historicalDailyHistory {
            usageHistoryRevision &+= 1
        }
        dataUsageSummary = nextSummary
    }

    public func refreshUsageSummaryForCurrentLocalDay() {
        refreshDataUsageSummary()
    }

    /// Restores the latest cached router counters when the profile's local usage store
    /// has not yet been hydrated, without lowering any more recent locally stored totals.
    public func restoreTodayUsageFromRouterSnapshot(
        downloadBytes: UInt64,
        uploadBytes: UInt64,
        for profileId: UUID
    ) {
        guard activeProfile?.id == profileId else { return }
        let profileKey = profileId.uuidString
        var usage = usageByProfile[profileKey] ?? ProfileUsage()
        let key = Self.dayKey(for: now())
        var day = usage.days[key] ?? ProfileUsage.Day()
        let restoredDownload = max(day.downloadBytes, downloadBytes)
        let restoredUpload = max(day.uploadBytes, uploadBytes)
        guard restoredDownload != day.downloadBytes || restoredUpload != day.uploadBytes else { return }
        let downloadDelta = restoredDownload - day.downloadBytes
        let uploadDelta = restoredUpload - day.uploadBytes
        day.downloadBytes = restoredDownload
        day.uploadBytes = restoredUpload
        usage.days[key] = day
        let totalDown = usage.totalDownloadBytes.addingReportingOverflow(downloadDelta)
        let totalUp = usage.totalUploadBytes.addingReportingOverflow(uploadDelta)
        usage.totalDownloadBytes = totalDown.overflow ? UInt64.max : totalDown.partialValue
        usage.totalUploadBytes = totalUp.overflow ? UInt64.max : totalUp.partialValue
        usageByProfile[profileKey] = usage
        saveUsage()
        refreshDataUsageSummary()
    }

    private func saveUsage() {
        if let data = try? JSONEncoder().encode(usageByProfile) {
            defaults.set(data, forKey: Keys.dataUsage)
        }

        let sharedProfiles = usageByProfile.mapValues { usage in
            SharedDailyUsageHistory.Profile(
                chartStartDayKey: usage.chartStartDayKey,
                days: usage.days.mapValues {
                    SharedDailyUsageHistory.Day(
                        downloadBytes: $0.downloadBytes,
                        uploadBytes: $0.uploadBytes
                    )
                }
            )
        }
        if let data = try? JSONEncoder().encode(SharedDailyUsageHistory(profiles: sharedProfiles)) {
            sharedDefaults.set(data, forKey: Keys.sharedDailyUsage)
        }
    }

    private func mergeSharedDailyUsageHistory() {
        guard let data = sharedDefaults.data(forKey: Keys.sharedDailyUsage),
              let sharedHistory = try? JSONDecoder().decode(SharedDailyUsageHistory.self, from: data) else {
            return
        }

        for (profileKey, sharedProfile) in sharedHistory.profiles {
            var usage = usageByProfile[profileKey] ?? ProfileUsage()
            for (dayKey, sharedDay) in sharedProfile.days {
                var day = usage.days[dayKey] ?? ProfileUsage.Day()
                day.downloadBytes = max(day.downloadBytes, sharedDay.downloadBytes)
                day.uploadBytes = max(day.uploadBytes, sharedDay.uploadBytes)
                usage.days[dayKey] = day
            }
            let daysDownloadSum = usage.days.values.reduce(UInt64(0)) { sum, day in
                let result = sum.addingReportingOverflow(day.downloadBytes)
                return result.overflow ? UInt64.max : result.partialValue
            }
            let daysUploadSum = usage.days.values.reduce(UInt64(0)) { sum, day in
                let result = sum.addingReportingOverflow(day.uploadBytes)
                return result.overflow ? UInt64.max : result.partialValue
            }
            usage.totalDownloadBytes = max(usage.totalDownloadBytes, daysDownloadSum)
            usage.totalUploadBytes = max(usage.totalUploadBytes, daysUploadSum)
            if usage.chartStartDayKey == nil {
                usage.chartStartDayKey = sharedProfile.chartStartDayKey
            }
            usageByProfile[profileKey] = usage
        }
    }

    /// Compares a reading with the last one from the same counter. `gap` is the time between them in seconds.
    private static func compare(
        download: UInt64,
        upload: UInt64,
        with usage: ProfileUsage,
        gap: TimeInterval?
    ) -> CounterReading {
        guard let lastDownload = usage.lastDownloadCounter, let lastUpload = usage.lastUploadCounter else {
            return .baseline
        }
        // A reconnect restarts both counters together. Reading that as two 32-bit wraps would add gigabytes
        // that were never transferred.
        let bothFell = download < lastDownload && upload < lastUpload
        let allow32BitWrap = usage.lastCounterSource?.is64Bit != true && !bothFell
        let counted = ProfileUsage.Day(
            downloadBytes: usageCounterDelta(previous: lastDownload, current: download, allow32BitWrap: allow32BitWrap),
            uploadBytes: usageCounterDelta(previous: lastUpload, current: upload, allow32BitWrap: allow32BitWrap)
        )
        let didRestart = counterDidReset(previous: lastDownload, current: download, allow32BitWrap: allow32BitWrap)
            || counterDidReset(previous: lastUpload, current: upload, allow32BitWrap: allow32BitWrap)

        let fallen = [(last: lastDownload, now: download), (last: lastUpload, now: upload)].filter { $0.now < $0.last }
        if !fallen.isEmpty {
            // Requests can overlap, so a reply can arrive after a newer one. A longer step back means the clock was
            // changed, and then nothing shows whether these are the bytes since a restart.
            if let gap, gap < 0 { return gap > -5 * 60 ? .outdated : .baseline }
            // A restart begins at zero. Counting a value just below the last one as that would add everything
            // the router has ever counted.
            let last = fallen.reduce(0) { $0 + Double($1.last) }
            let now = fallen.reduce(0) { $0 + Double($1.now) }
            if didRestart, now >= last * 0.99 { return .outdated }
        }

        // More than 10 Gbps isn't traffic, as in `HuaweiOntClient`. A rise gets extra time, because the router
        // can update its counters less often than the app reads them.
        if let gap, gap >= 0 {
            let seconds = fallen.isEmpty ? gap + 15 : gap
            guard Double(max(counted.downloadBytes, counted.uploadBytes)) <= seconds * 1_250_000_000 else {
                return .baseline
            }
        }
        return .usage(counted, didRestart: didRestart)
    }

    private static func usageCounterDelta(previous: UInt64, current: UInt64, allow32BitWrap: Bool) -> UInt64 {
        if current >= previous { return current - previous }
        if allow32BitWrap, previous <= UInt64(UInt32.max), previous > UInt64(UInt32.max) / 2 {
            return (UInt64(UInt32.max) + 1 - previous) + current
        }
        // The WAN/GPON session likely reset. Count bytes since the reset and resume from this value.
        return current
    }

    private static func counterDidReset(previous: UInt64, current: UInt64, allow32BitWrap: Bool) -> Bool {
        guard current < previous else { return false }
        // Preserve the existing 32-bit wrap handling; only other backwards moves are resets.
        if allow32BitWrap, previous <= UInt64(UInt32.max), previous > UInt64(UInt32.max) / 2 {
            return false
        }
        return true
    }

    private static func dayKey(for date: Date) -> String {
        UsageCalendarDay.key(for: date)
    }

    private static func date(fromDayKey key: String) -> Date? {
        UsageCalendarDay.date(from: key)
    }

    public func recordDetection(for profileId: UUID, model: String?, cfgMode: String?) {
        guard let index = profiles.firstIndex(where: { $0.id == profileId }) else { return }
        var changed = false
        if let model, !model.isEmpty, profiles[index].detectedModel != model {
            profiles[index].detectedModel = model
            changed = true
        }
        if let cfgMode, !cfgMode.isEmpty, profiles[index].cfgMode != cfgMode {
            profiles[index].cfgMode = cfgMode
            changed = true
        }
        if changed { saveProfiles() }
    }

    // MARK: Per-profile device aliases (keyed by MAC)

    public func alias(for mac: String) -> String? {
        guard let id = activeProfile?.id else { return nil }
        return alias(for: mac, profileId: id)
    }

    public func setAlias(_ alias: String, for mac: String) {
        guard let id = activeProfile?.id else { return }
        setAlias(alias, for: mac, profileId: id)
    }

    public func alias(for mac: String, profileId: UUID) -> String? {
        profileAliases[profileId.uuidString]?[mac.lowercased()]
    }

    public func setAlias(_ alias: String, for mac: String, profileId: UUID) {
        let key = profileId.uuidString
        var dict = profileAliases[key] ?? [:]
        let trimmed = alias.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            dict.removeValue(forKey: mac.lowercased())
        } else {
            dict[mac.lowercased()] = trimmed
        }
        if dict.isEmpty {
            profileAliases.removeValue(forKey: key)
        } else {
            profileAliases[key] = dict
        }
        saveAliases()
    }

    // MARK: Migration & persistence

    private func migrateFromV1() {
        let legacyHost = defaults.string(forKey: Keys.legacyHost)
        let legacyUser = defaults.string(forKey: Keys.legacyUsername)
        let legacyAliases = defaults.dictionary(forKey: Keys.legacyAliases) as? [String: String]
        let legacyPassword = passwordStore.password(forAccount: Keys.legacyKeychainAccount)

        let hasLegacyData = legacyHost != nil
            || legacyUser != nil
            || (legacyAliases?.isEmpty == false)
            || (legacyPassword?.isEmpty == false)

        if hasLegacyData {
            let trimmedHost = legacyHost?.trimmingCharacters(in: .whitespaces) ?? ""
            let host = trimmedHost.isEmpty ? "192.168.100.1" : trimmedHost
            let trimmedUser = legacyUser?.trimmingCharacters(in: .whitespaces) ?? ""
            let username = trimmedUser.isEmpty ? "root" : trimmedUser

            let profile = RouterProfile(
                id: UUID(),
                name: "Previous router",
                host: host,
                username: username,
                lastUsed: Date()
            )
            profiles = [profile]
            activeProfileId = profile.id

            if let legacyAliases, !legacyAliases.isEmpty {
                let normalized = Dictionary(
                    legacyAliases.map { ($0.key.lowercased(), $0.value) },
                    uniquingKeysWith: { _, latest in latest }
                )
                profileAliases[profile.id.uuidString] = normalized
                saveAliases()
            }

            if let legacyPassword, !legacyPassword.isEmpty {
                passwordStore.setPassword(legacyPassword, forAccount: profile.id.uuidString)
                // Only remove the legacy Keychain item once the per-profile copy is confirmed readable.
                if passwordStore.password(forAccount: profile.id.uuidString) == legacyPassword {
                    passwordStore.deletePassword(forAccount: Keys.legacyKeychainAccount)
                }
            }

            saveProfiles()
        }

        defaults.set(true, forKey: Keys.migrated)
    }

    private func saveProfiles() {
        if let data = try? JSONEncoder().encode(profiles) {
            defaults.set(data, forKey: Keys.profiles)
        }
    }

    private func saveActiveProfileId() {
        if let activeProfileId {
            defaults.set(activeProfileId.uuidString, forKey: Keys.activeProfileId)
        } else {
            defaults.removeObject(forKey: Keys.activeProfileId)
        }
    }

    private func saveAliases() {
        defaults.set(profileAliases, forKey: Keys.profileAliases)
    }

    private static func cleanName(_ raw: String, fallbackHost: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        let hostTrimmed = fallbackHost.trimmingCharacters(in: .whitespaces)
        return hostTrimmed.isEmpty ? "Router" : hostTrimmed
    }

    private static func cleanUsername(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? "root" : trimmed
    }
}

private extension UInt64 {
    /// The sum, or the maximum instead of an overflow.
    func clampedSum(_ other: UInt64) -> UInt64 {
        let (total, overflow) = addingReportingOverflow(other)
        return overflow ? .max : total
    }
}
