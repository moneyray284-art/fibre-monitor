import Foundation

/// Remembers how the router answered recent requests, for the connection report.
/// It never stores content: replies can hold Wi-Fi passwords, tokens and device names.
final class RouterRequestLog: @unchecked Sendable {
    struct Entry: Equatable, Sendable {
        let method: String
        let host: String
        let path: String
        let outcome: String
        var count = 1
    }

    private let lock = NSLock()
    private let limit = 60
    private var storage: [Entry] = []

    /// Oldest first. Repeats of the same outcome share one entry, so live polling can't push the login out.
    var entries: [Entry] {
        lock.lock(); defer { lock.unlock() }
        return storage
    }

    func record(_ request: OntRequest, host: String, outcome: String) {
        let path = request.path.components(separatedBy: "?")[0]
        let entry = Entry(method: request.method.rawValue, host: host, path: path, outcome: outcome)
        lock.lock(); defer { lock.unlock() }
        let known = storage.firstIndex {
            $0.method == entry.method && $0.host == host && $0.path == path && $0.outcome == outcome
        }
        if let known {
            storage[known].count += 1
            return
        }
        storage.append(entry)
        if storage.count > limit { storage.removeFirst(storage.count - limit) }
    }

    /// The kind of reply, without quoting it. Redirects name their target page.
    static func outcome(of reply: String) -> String {
        let text = HuaweiJs.clean(reply)
        if text.isEmpty { return "empty reply" }
        if HuaweiOntClient.looksLikeLoginPage(text) { return "login page" }
        // Full pages contain many links; only a short reply is a redirect.
        if text.utf8.count < 2_000, let target = redirectTarget(in: text) { return "sent to \(target)" }
        return text.lowercased().contains("<html") ? "web page" : "data"
    }

    static func outcome(of error: Error) -> String {
        if case .pageUnavailable? = error as? OntError { return "not found (HTTP 404)" }
        if isCertificateError(error) { return "HTTPS certificate not trusted" }
        guard let url = error as? URLError else { return "failed" }
        switch url.code {
        case .badServerResponse:
            let status = (url as NSError).userInfo[URLSessionOntTransport.statusCodeKey] as? Int
            return status.map { "refused (HTTP \($0))" } ?? "refused"
        case .timedOut:
            return "timed out"
        default:
            return "network error \(url.code.rawValue)"
        }
    }

    static func isCertificateError(_ error: Error) -> Bool {
        guard let url = error as? URLError else { return false }
        switch url.code {
        case .secureConnectionFailed, .serverCertificateUntrusted, .serverCertificateHasBadDate,
             .serverCertificateHasUnknownRoot, .serverCertificateNotYetValid:
            return true
        default:
            return false
        }
    }

    /// Target of a script redirect, without its query. Only plain page names match, so nothing private can.
    private static func redirectTarget(in text: String) -> String? {
        let pattern = #"(?:pageName\s*=|location(?:\.href)?\s*=|location\.replace\()\s*["']([A-Za-z0-9_./-]{1,60})(?:\?[^"']*)?["']"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let range = Range(match.range(at: 1), in: text) else { return nil }
        return String(text[range])
    }
}

/// Passes every request on and notes its outcome.
final class LoggingOntTransport: OntTransport {
    private let base: OntTransport
    private let log: RouterRequestLog

    init(base: OntTransport, log: RouterRequestLog) {
        self.base = base
        self.log = log
    }

    var requiresWiFiForRouterRequests: Bool { base.requiresWiFiForRouterRequests }

    func send(_ request: OntRequest, host: String) async throws -> String {
        do {
            let reply = try await base.send(request, host: host)
            log.record(request, host: host, outcome: RouterRequestLog.outcome(of: reply))
            return reply
        } catch {
            // The app stopped waiting; that says nothing about the router.
            if !(error is CancellationError), (error as? URLError)?.code != .cancelled {
                log.record(request, host: host, outcome: RouterRequestLog.outcome(of: error))
            }
            throw error
        }
    }

    func resetSession(host: String) async { await base.resetSession(host: host) }
    func validateRouterNetwork() async throws { try await base.validateRouterNetwork() }
    func cancelPendingRequests() async { await base.cancelPendingRequests() }
}
