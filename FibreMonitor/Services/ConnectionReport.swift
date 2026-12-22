import Foundation

/// Text the user can send when a router doesn't work with the app. It describes how the router behaves and
/// leaves out passwords, tokens, a custom username, device names and Wi-Fi names.
struct ConnectionReport {
    var appVersion: String
    var systemVersion: String
    var routerType: String
    var host: String
    var usesDefaultUsername: Bool
    var model: String?
    var mode: String?
    var status: String
    var message: String?
    /// Read only while not connected: it shows which login the router expects.
    var loginPage: LoginPage?
    var requests: [RouterRequestLog.Entry]

    var text: String {
        var lines = [
            "LinkWave connection report",
            "App: \(appVersion), iOS \(systemVersion)",
            "Router: \(routerType) at \(host)",
            "Username: \(usesDefaultUsername ? "root (the app's default)" : "changed from the app's default")",
            "Model: \(model ?? "unknown"), mode: \(mode ?? "unknown")",
            "Status: \(status)",
        ]
        if let message { lines.append("Message: \(message)") }

        if let loginPage {
            lines += ["", "Login page"]
            lines += loginPage.lines
        }

        lines += ["", "Requests, oldest first"]
        if requests.isEmpty { lines.append("None yet") }
        lines += requests.map { entry in
            "\(entry.method) \(entry.host)\(entry.path): \(entry.outcome)" + (entry.count > 1 ? " (\(entry.count) times)" : "")
        }
        return lines.joined(separator: "\n")
    }

    /// What the router's public start page says about its login.
    struct LoginPage {
        var lines: [String]

        init(page: String) {
            let lower = page.lowercased()
            let hints = ["base64", "md5", "sha256", "pbkdf2", "rsaencrypt", "jsencrypt", "checkcode"]
                .filter { lower.contains($0) }
            lines = [
                "Reply: \(RouterRequestLog.outcome(of: page))",
                "Title: \(Self.firstMatch(#"<title>\s*([^<]{1,60})"#, in: page) ?? "none")",
                "Model: \(Self.plain(HuaweiJs.stringVar("ProductName", in: page)))",
                "Mode: \(Self.plain(HuaweiJs.stringVar("CfgMode", in: page)))",
                "Password handling: \(hints.isEmpty ? "unknown" : hints.joined(separator: ", "))",
                "Files: \(Self.files(in: page).joined(separator: ", "))",
            ]
        }

        init(error: Error) {
            lines = ["Couldn't read it: \(RouterRequestLog.outcome(of: error))"]
        }

        private static func plain(_ value: String?) -> String {
            let text = (value ?? "").filter { $0.isLetter || $0.isNumber || " -_.".contains($0) }.prefix(40)
            return text.isEmpty ? "unknown" : String(text)
        }

        private static func firstMatch(_ pattern: String, in text: String) -> String? {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
                  let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
                  let range = Range(match.range(at: 1), in: text) else { return nil }
            return text[range].trimmingCharacters(in: .whitespacesAndNewlines)
        }

        /// Pages and scripts the login page refers to, which show the login it uses.
        private static func files(in page: String) -> [String] {
            guard let regex = try? NSRegularExpression(pattern: #"[A-Za-z0-9_./-]{1,80}\.(?:asp|cgi|js)\b"#) else { return [] }
            var files: [String] = []
            for match in regex.matches(in: page, range: NSRange(page.startIndex..., in: page)) {
                guard let range = Range(match.range, in: page), files.count < 25 else { continue }
                let file = String(page[range])
                if !files.contains(file) { files.append(file) }
            }
            return files
        }
    }
}
