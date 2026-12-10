import Foundation

public enum AppGroupResolver {
    public static let fallbackIdentifier = "group.dev.mattdev0.fibremonitor"
    private static let cachedIdentifier: String = computeIdentifier()

    public static func resolve() -> String {
        cachedIdentifier
    }

    private static func computeIdentifier() -> String {
        if let candidates = Bundle.main.object(forInfoDictionaryKey: "ALTAppGroups") as? [String],
           let valid = candidates.first(where: hasContainer) { return valid }
        if let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
           let data = try? Data(contentsOf: url),
           let start = data.range(of: Data("<plist".utf8))?.lowerBound,
           let end = data.range(of: Data("</plist>".utf8), in: start..<data.endIndex)?.upperBound,
           let plist = (try? PropertyListSerialization.propertyList(from: data.subdata(in: start..<end), format: nil)) as? [String: Any],
           let entitlements = plist["Entitlements"] as? [String: Any],
           let groups = entitlements["com.apple.security.application-groups"] as? [String],
           let valid = groups.first(where: hasContainer) { return valid }
        return fallbackIdentifier
    }

    private static func hasContainer(_ identifier: String) -> Bool {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: identifier) != nil
    }
}

