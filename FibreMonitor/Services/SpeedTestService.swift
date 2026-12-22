import Foundation
import Security

public struct SpeedTestServerInfo: Codable, Equatable, Sendable {
    public let provider: String
    public let location: String
    public let countryCode: String?
    public let host: String?
    public let ispName: String?
    public let clientLocation: String?

    public init(
        provider: String,
        location: String,
        countryCode: String? = nil,
        host: String? = nil,
        ispName: String? = nil,
        clientLocation: String? = nil
    ) {
        self.provider = provider
        self.location = location
        self.countryCode = countryCode
        self.host = host
        self.ispName = ispName
        self.clientLocation = clientLocation
    }

    public var displayName: String {
        location.isEmpty ? provider : "\(provider) · \(location)"
    }
}

public enum SpeedTestGrade: String, Codable, Equatable, Sendable {
    case aPlus = "A+"
    case a = "A"
    case b = "B"
    case c = "C"
    case d = "D"

    public static func evaluate(
        downMbps: Double,
        upMbps: Double,
        pingMs: Double,
        jitterMs: Double,
        downloadLoadedPingMs: Double? = nil,
        uploadLoadedPingMs: Double? = nil
    ) -> SpeedTestGrade {
        let loadedMax = [downloadLoadedPingMs, uploadLoadedPingMs].compactMap { $0 }.max()
        let bufferbloatMs = loadedMax.map { max(0, $0 - pingMs) } ?? 0

        if downMbps >= 100 && upMbps >= 30 && pingMs <= 20 && jitterMs <= 5 && bufferbloatMs <= 25 {
            return .aPlus
        }
        if downMbps >= 50 && upMbps >= 15 && pingMs <= 35 && jitterMs <= 10 && bufferbloatMs <= 50 {
            return .a
        }
        if downMbps >= 25 && upMbps >= 8 && pingMs <= 60 && jitterMs <= 20 {
            return .b
        }
        if downMbps >= 10 && upMbps >= 3 && pingMs <= 100 {
            return .c
        }
        return .d
    }
}

struct SpeedTestResult: Equatable, Sendable {
    let pingMs: Double
    let jitterMs: Double
    let downloadMbps: Double
    let uploadMbps: Double
    let downloadLoadedPingMs: Double?
    let uploadLoadedPingMs: Double?
    let server: SpeedTestServerInfo?

    init(
        pingMs: Double,
        jitterMs: Double,
        downloadMbps: Double,
        uploadMbps: Double,
        downloadLoadedPingMs: Double? = nil,
        uploadLoadedPingMs: Double? = nil,
        server: SpeedTestServerInfo? = nil
    ) {
        self.pingMs = pingMs
        self.jitterMs = jitterMs
        self.downloadMbps = downloadMbps
        self.uploadMbps = uploadMbps
        self.downloadLoadedPingMs = downloadLoadedPingMs
        self.uploadLoadedPingMs = uploadLoadedPingMs
        self.server = server
    }

    var downMbps: Double { downloadMbps }
    var upMbps: Double { uploadMbps }

    var grade: SpeedTestGrade {
        SpeedTestGrade.evaluate(
            downMbps: downloadMbps,
            upMbps: uploadMbps,
            pingMs: pingMs,
            jitterMs: jitterMs,
            downloadLoadedPingMs: downloadLoadedPingMs,
            uploadLoadedPingMs: uploadLoadedPingMs
        )
    }
}

public struct SpeedTestRecord: Codable, Identifiable, Equatable {
    public let id: UUID
    public let timestamp: Date
    public let pingMs: Double
    public let jitterMs: Double
    public let downMbps: Double
    public let upMbps: Double
    public let downloadLoadedPingMs: Double?
    public let uploadLoadedPingMs: Double?
    public let server: SpeedTestServerInfo?

    public init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        pingMs: Double,
        jitterMs: Double,
        downMbps: Double,
        upMbps: Double,
        downloadLoadedPingMs: Double? = nil,
        uploadLoadedPingMs: Double? = nil,
        server: SpeedTestServerInfo? = nil
    ) {
        self.id = id
        self.timestamp = timestamp
        self.pingMs = pingMs
        self.jitterMs = jitterMs
        self.downMbps = downMbps
        self.upMbps = upMbps
        self.downloadLoadedPingMs = downloadLoadedPingMs
        self.uploadLoadedPingMs = uploadLoadedPingMs
        self.server = server
    }

    private enum CodingKeys: String, CodingKey {
        case id, timestamp, pingMs, jitterMs, downMbps, upMbps
        case downloadLoadedPingMs, uploadLoadedPingMs, server
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? values.decode(UUID.self, forKey: .id)) ?? UUID()
        timestamp = (try? values.decode(Date.self, forKey: .timestamp)) ?? .distantPast
        pingMs = try values.decode(Double.self, forKey: .pingMs)
        jitterMs = try values.decode(Double.self, forKey: .jitterMs)
        downMbps = try values.decode(Double.self, forKey: .downMbps)
        upMbps = try values.decode(Double.self, forKey: .upMbps)
        downloadLoadedPingMs = try values.decodeIfPresent(Double.self, forKey: .downloadLoadedPingMs)
        uploadLoadedPingMs = try values.decodeIfPresent(Double.self, forKey: .uploadLoadedPingMs)
        server = try values.decodeIfPresent(SpeedTestServerInfo.self, forKey: .server)
    }

    public var grade: SpeedTestGrade {
        SpeedTestGrade.evaluate(
            downMbps: downMbps,
            upMbps: upMbps,
            pingMs: pingMs,
            jitterMs: jitterMs,
            downloadLoadedPingMs: downloadLoadedPingMs,
            uploadLoadedPingMs: uploadLoadedPingMs
        )
    }

    var result: SpeedTestResult {
        SpeedTestResult(
            pingMs: pingMs,
            jitterMs: jitterMs,
            downloadMbps: downMbps,
            uploadMbps: upMbps,
            downloadLoadedPingMs: downloadLoadedPingMs,
            uploadLoadedPingMs: uploadLoadedPingMs,
            server: server
        )
    }
}

enum SpeedTestPhase: String, Equatable, Sendable {
    case idle = "Ready"
    case detecting = "Detecting optimal server"
    case ping = "Checking latency"
    case download = "Measuring download"
    case upload = "Measuring upload"
}

struct SpeedTestProgress: Equatable, Sendable {
    typealias Phase = SpeedTestPhase

    var phase: SpeedTestPhase
    var liveDownKbps: Double
    var liveUpKbps: Double
    var pingMs: Double?
    var jitterMs: Double?
    var downloadLoadedPingMs: Double?
    var uploadLoadedPingMs: Double?
    var testDownMbps: Double?
    var testUpMbps: Double?
    var server: SpeedTestServerInfo?
    var fraction: Double
    var detail: String
    var elapsed: TimeInterval?

    var currentMbps: Double? {
        switch phase {
        case .download: liveDownKbps / 1_000
        case .upload: liveUpKbps / 1_000
        case .idle, .detecting, .ping: nil
        }
    }

    init(
        phase: SpeedTestPhase,
        fraction: Double = 0,
        detail: String = "",
        currentMbps: Double? = nil,
        pingMs: Double? = nil,
        jitterMs: Double? = nil,
        downloadLoadedPingMs: Double? = nil,
        uploadLoadedPingMs: Double? = nil,
        elapsed: TimeInterval? = nil,
        liveDownKbps: Double = 0,
        liveUpKbps: Double = 0,
        testDownMbps: Double? = nil,
        testUpMbps: Double? = nil,
        server: SpeedTestServerInfo? = nil
    ) {
        self.phase = phase
        self.fraction = fraction
        self.detail = detail
        self.pingMs = pingMs
        self.jitterMs = jitterMs
        self.downloadLoadedPingMs = downloadLoadedPingMs
        self.uploadLoadedPingMs = uploadLoadedPingMs
        self.elapsed = elapsed
        self.liveDownKbps = phase == .download ? (currentMbps ?? 0) * 1_000 : liveDownKbps
        self.liveUpKbps = phase == .upload ? (currentMbps ?? 0) * 1_000 : liveUpKbps
        self.testDownMbps = testDownMbps
        self.testUpMbps = testUpMbps
        self.server = server
    }
}

enum SpeedTestFailure: LocalizedError {
    case networkUnavailable
    case serversUnavailable
    case latencyFailed
    case downloadFailed
    case uploadFailed

    var errorDescription: String? {
        switch self {
        case .networkUnavailable:
            "Connect to Wi-Fi with internet access, then retry."
        case .serversUnavailable:
            "Couldn't reach a test server. Check your connection and retry."
        case .latencyFailed:
            "Couldn't measure latency. Check your connection and retry."
        case .downloadFailed:
            "The download test failed. Check your connection and retry."
        case .uploadFailed:
            "The upload test failed. Check your connection and retry."
        }
    }
}

final class LockedCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Int64 = 0

    func add(_ amount: Int64) {
        guard amount > 0 else { return }
        lock.lock()
        value += amount
        lock.unlock()
    }

    var total: Int64 {
        lock.lock()
        defer { lock.unlock() }
        return value
    }
}

final class LoadedLatencyRecorder: @unchecked Sendable {
    /// Shorter waits only mean the test ended while a probe was in flight.
    private static let minimumUnansweredWaitMs = 1_000.0

    private let lock = NSLock()
    private var samples: [Double] = []

    func add(_ rttMs: Double) {
        guard rttMs.isFinite, rttMs > 0 else { return }
        lock.lock()
        samples.append(rttMs)
        lock.unlock()
    }

    /// Counts a probe that got no reply as at least as slow as the time spent waiting for it.
    /// Without this a line too congested to answer would look like it had no added delay.
    func addUnanswered(waitedMs: Double, error: Error) {
        guard let code = (error as? URLError)?.code,
              code == .timedOut || code == .cancelled,
              waitedMs >= Self.minimumUnansweredWaitMs else { return }
        add(waitedMs)
    }

    var medianMs: Double? {
        lock.lock()
        let copy = samples
        lock.unlock()
        guard !copy.isEmpty else { return nil }
        let sorted = copy.sorted()
        let mid = sorted.count / 2
        if sorted.count.isMultiple(of: 2) {
            return (sorted[mid - 1] + sorted[mid]) / 2
        }
        return sorted[mid]
    }
}

private final class URLSessionTaskBox: @unchecked Sendable {
    private let lock = NSLock()
    private var task: URLSessionTask?
    private var cancelled = false

    func set(_ task: URLSessionTask) {
        lock.lock()
        self.task = task
        let shouldCancel = cancelled
        lock.unlock()
        if shouldCancel { task.cancel() }
    }

    func cancel() {
        lock.lock()
        cancelled = true
        let task = self.task
        lock.unlock()
        task?.cancel()
    }
}

struct LatencyProbeSample: Sendable {
    var rttMs: Double?
    var reusedConnection: Bool
    var cfRayColo: String?

    init(rttMs: Double?, reusedConnection: Bool, cfRayColo: String? = nil) {
        self.rttMs = rttMs
        self.reusedConnection = reusedConnection
        self.cfRayColo = cfRayColo
    }
}

final class LatencyProbeSession: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private struct PendingProbe {
        let continuation: CheckedContinuation<LatencyProbeSample, Error>
        var response: HTTPURLResponse?
        var metrics: URLSessionTaskMetrics?
    }

    private let lock = NSLock()
    private var pending: [Int: PendingProbe] = [:]
    private var activeTasks: [Int: URLSessionTask] = [:]
    private var isFinished = false

    private lazy var session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.allowsCellularAccess = false
        configuration.waitsForConnectivity = false
        configuration.httpMaximumConnectionsPerHost = 1
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        configuration.timeoutIntervalForRequest = 4.5
        configuration.timeoutIntervalForResource = 6
        return URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
    }()

    override init() {
        super.init()
        _ = session
    }

    deinit {
        session.invalidateAndCancel()
    }

    func probe(_ url: URL, sendRangeHeader: Bool = true) async throws -> LatencyProbeSample {
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.httpBody = nil
        request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        request.timeoutInterval = 4.5
        if sendRangeHeader {
            request.setValue("bytes=0-0", forHTTPHeaderField: "Range")
        }
        request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
        let taskBox = URLSessionTaskBox()

        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<LatencyProbeSample, Error>) in
                guard let task = makeTask(for: request, continuation: continuation) else {
                    continuation.resume(throwing: CancellationError())
                    return
                }
                taskBox.set(task)
                task.resume()
            }
        } onCancel: {
            taskBox.cancel()
        }
    }

    func cancelAll() {
        lock.lock()
        let tasks = Array(activeTasks.values)
        lock.unlock()
        tasks.forEach { $0.cancel() }
    }

    func finish() {
        lock.lock()
        isFinished = true
        lock.unlock()
        session.finishTasksAndInvalidate()
    }

    func urlSession(
        _ session: URLSession,
        dataTask: URLSessionDataTask,
        didReceive response: URLResponse,
        completionHandler: @escaping (URLSession.ResponseDisposition) -> Void
    ) {
        guard let http = response as? HTTPURLResponse else {
            completionHandler(.cancel)
            return
        }
        setResponse(http, taskID: dataTask.taskIdentifier)
        completionHandler((200..<300).contains(http.statusCode) || http.statusCode == 206 ? .allow : .cancel)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didFinishCollecting metrics: URLSessionTaskMetrics) {
        lock.lock()
        pending[task.taskIdentifier]?.metrics = metrics
        lock.unlock()
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        let probe = remove(taskID: task.taskIdentifier)
        guard let probe else { return }

        if let error {
            probe.continuation.resume(throwing: error)
            return
        }

        guard let response = probe.response ?? task.response as? HTTPURLResponse,
              (200..<300).contains(response.statusCode) || response.statusCode == 206 else {
            probe.continuation.resume(throwing: SpeedTestFailure.latencyFailed)
            return
        }

        let cfColo = Self.cloudflareColo(in: response)

        guard let transaction = probe.metrics?.transactionMetrics.last,
              let requestStart = transaction.requestStartDate,
              let responseStart = transaction.responseStartDate else {
            probe.continuation.resume(returning: LatencyProbeSample(rttMs: nil, reusedConnection: false, cfRayColo: cfColo))
            return
        }

        let rawRTT = responseStart.timeIntervalSince(requestStart) * 1_000
        guard rawRTT.isFinite, rawRTT > 0 else {
            probe.continuation.resume(returning: LatencyProbeSample(
                rttMs: nil,
                reusedConnection: transaction.isReusedConnection,
                cfRayColo: cfColo
            ))
            return
        }

        let timingResponse = transaction.response as? HTTPURLResponse ?? response
        let serverDuration = Self.serverTimingDurationMilliseconds(in: timingResponse)
        let removedDuration = min(max(0, serverDuration), rawRTT * 0.70)
        let correctedRTT = max(0.8, rawRTT - removedDuration)
        probe.continuation.resume(returning: LatencyProbeSample(
            rttMs: correctedRTT,
            reusedConnection: transaction.isReusedConnection,
            cfRayColo: cfColo
        ))
    }

    /// Creates and registers a task in one step. Returns nil once the session is finished, because
    /// URLSession raises an exception when asked for a task after it has been invalidated.
    private func makeTask(
        for request: URLRequest,
        continuation: CheckedContinuation<LatencyProbeSample, Error>
    ) -> URLSessionTask? {
        lock.lock()
        defer { lock.unlock() }
        guard !isFinished else { return nil }
        let task = session.dataTask(with: request)
        pending[task.taskIdentifier] = PendingProbe(continuation: continuation)
        activeTasks[task.taskIdentifier] = task
        return task
    }

    private func setResponse(_ response: HTTPURLResponse, taskID: Int) {
        lock.lock()
        pending[taskID]?.response = response
        lock.unlock()
    }

    private func remove(taskID: Int) -> PendingProbe? {
        lock.lock()
        defer { lock.unlock() }
        activeTasks.removeValue(forKey: taskID)
        return pending.removeValue(forKey: taskID)
    }

    private static func serverTimingDurationMilliseconds(in response: HTTPURLResponse) -> Double {
        guard let header = response.value(forHTTPHeaderField: "Server-Timing") else { return 0 }
        return header.split(separator: ",").reduce(0.0) { total, entry in
            let value = entry.split(separator: ";").compactMap { component -> Double? in
                let part = component.trimmingCharacters(in: .whitespacesAndNewlines)
                guard part.lowercased().hasPrefix("dur=") else { return nil }
                return Double(String(part.dropFirst(4)))
            }.reduce(0.0, +)
            return total + value
        }
    }

    private static func cloudflareColo(in response: HTTPURLResponse) -> String? {
        guard let ray = response.value(forHTTPHeaderField: "cf-ray"),
              let suffix = ray.split(separator: "-").last else { return nil }
        let code = String(suffix).trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        return code.count == 3 ? code : nil
    }
}

private enum TransferDirection: Equatable, Sendable {
    case download
    case upload
}

private struct TransferWorkerResult: Sendable {
    let bytes: Int64
    let failed: Bool
}

/// The server answered a transfer with an error status.
struct TransferRejection: Error, Equatable {
    let statusCode: Int

    /// Asking again within the same test would get the same answer.
    var isPermanent: Bool { (400..<500).contains(statusCode) && statusCode != 408 }
}

final class HTTPTransferSession: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private struct PendingTransfer {
        let continuation: CheckedContinuation<Int64, Error>
        let direction: TransferDirection
        let counters: [LockedCounter]
        var response: HTTPURLResponse?
        var transferredBytes: Int64 = 0
    }

    private let lock = NSLock()
    private var pending: [Int: PendingTransfer] = [:]
    private var activeTasks: [Int: URLSessionTask] = [:]
    private var isFinished = false
    private let protocolClasses: [AnyClass]?

    private lazy var session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.allowsCellularAccess = false
        configuration.waitsForConnectivity = false
        configuration.httpMaximumConnectionsPerHost = 8
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        configuration.timeoutIntervalForRequest = 14
        configuration.timeoutIntervalForResource = 18
        if let protocolClasses { configuration.protocolClasses = protocolClasses }
        return URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
    }()

    /// `protocolClasses` lets tests answer requests without a server.
    init(protocolClasses: [AnyClass]? = nil) {
        self.protocolClasses = protocolClasses
        super.init()
        _ = session
    }

    deinit {
        session.invalidateAndCancel()
    }

    func download(_ url: URL, counters: [LockedCounter]) async throws -> Int64 {
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        request.timeoutInterval = 14
        request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
        request.setValue("identity", forHTTPHeaderField: "Accept-Encoding")
        return try await perform(request, body: nil, direction: .download, counters: counters)
    }

    func upload(_ url: URL, body: Data, counters: [LockedCounter]) async throws -> Int64 {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        request.timeoutInterval = 14
        request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
        request.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
        request.setValue("identity", forHTTPHeaderField: "Accept-Encoding")
        return try await perform(request, body: body, direction: .upload, counters: counters)
    }

    func cancelAll() {
        lock.lock()
        let tasks = Array(activeTasks.values)
        lock.unlock()
        tasks.forEach { $0.cancel() }
    }

    func finish() {
        lock.lock()
        isFinished = true
        lock.unlock()
        session.finishTasksAndInvalidate()
    }

    func urlSession(
        _ session: URLSession,
        dataTask: URLSessionDataTask,
        didReceive response: URLResponse,
        completionHandler: @escaping (URLSession.ResponseDisposition) -> Void
    ) {
        guard let http = response as? HTTPURLResponse else {
            completionHandler(.cancel)
            return
        }
        setResponse(http, taskID: dataTask.taskIdentifier)
        completionHandler((200..<300).contains(http.statusCode) || http.statusCode == 206 ? .allow : .cancel)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        guard !data.isEmpty else { return }
        record(bytes: Int64(data.count), taskID: dataTask.taskIdentifier)
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didSendBodyData bytesSent: Int64,
        totalBytesSent: Int64,
        totalBytesExpectedToSend: Int64
    ) {
        record(bytes: bytesSent, taskID: task.taskIdentifier)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        let transfer = remove(taskID: task.taskIdentifier)
        guard let transfer else { return }

        if let response = transfer.response,
           !Self.accepts(response.statusCode, direction: transfer.direction) {
            transfer.continuation.resume(throwing: TransferRejection(statusCode: response.statusCode))
            return
        }

        if let error {
            transfer.continuation.resume(throwing: error)
            return
        }

        let directionFailure = transfer.direction == .download
            ? SpeedTestFailure.downloadFailed
            : SpeedTestFailure.uploadFailed
        guard let response = transfer.response ?? task.response as? HTTPURLResponse,
              Self.accepts(response.statusCode, direction: transfer.direction),
              transfer.transferredBytes > 0 else {
            transfer.continuation.resume(throwing: directionFailure)
            return
        }
        transfer.continuation.resume(returning: transfer.transferredBytes)
    }

    private func perform(
        _ request: URLRequest,
        body: Data?,
        direction: TransferDirection,
        counters: [LockedCounter]
    ) async throws -> Int64 {
        let taskBox = URLSessionTaskBox()

        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Int64, Error>) in
                guard let task = makeTask(
                    for: request,
                    body: body,
                    continuation: continuation,
                    direction: direction,
                    counters: counters
                ) else {
                    continuation.resume(throwing: CancellationError())
                    return
                }
                taskBox.set(task)
                task.resume()
            }
        } onCancel: {
            taskBox.cancel()
        }
    }

    /// Creates and registers a task in one step. Returns nil once the session is finished, because
    /// URLSession raises an exception when asked for a task after it has been invalidated.
    private func makeTask(
        for request: URLRequest,
        body: Data?,
        continuation: CheckedContinuation<Int64, Error>,
        direction: TransferDirection,
        counters: [LockedCounter]
    ) -> URLSessionTask? {
        lock.lock()
        defer { lock.unlock() }
        guard !isFinished else { return nil }
        let task: URLSessionTask
        if let body {
            task = session.uploadTask(with: request, from: body)
        } else {
            task = session.dataTask(with: request)
        }
        pending[task.taskIdentifier] = PendingTransfer(
            continuation: continuation,
            direction: direction,
            counters: counters
        )
        activeTasks[task.taskIdentifier] = task
        return task
    }

    private func setResponse(_ response: HTTPURLResponse, taskID: Int) {
        lock.lock()
        pending[taskID]?.response = response
        lock.unlock()
    }

    private func record(bytes: Int64, taskID: Int) {
        guard bytes > 0 else { return }
        lock.lock()
        guard var transfer = pending[taskID] else {
            lock.unlock()
            return
        }
        transfer.transferredBytes += bytes
        let counters = transfer.counters
        pending[taskID] = transfer
        lock.unlock()
        counters.forEach { $0.add(bytes) }
    }

    private func remove(taskID: Int) -> PendingTransfer? {
        lock.lock()
        defer { lock.unlock() }
        activeTasks.removeValue(forKey: taskID)
        return pending.removeValue(forKey: taskID)
    }

    private static func accepts(_ status: Int, direction: TransferDirection) -> Bool {
        switch direction {
        case .download:
            (200..<300).contains(status) || status == 206
        case .upload:
            (200..<300).contains(status)
        }
    }
}

enum SpeedTestEngine {
    private static let cloudflareMetaURL = URL(string: "https://speed.cloudflare.com/meta")!
    private static let cloudflarePingURL = URL(string: "https://speed.cloudflare.com/__down?bytes=0")!
    /// Cloudflare refuses requests for 100,000,000 bytes or more with HTTP 403.
    static let cloudflareDownloadBytes = 50_000_000
    private static let cloudflareDownloadURL = URL(string: "https://speed.cloudflare.com/__down?bytes=\(cloudflareDownloadBytes)")!
    private static let cloudflareUploadURL = URL(string: "https://speed.cloudflare.com/__up")!
    private static let fastDiscoveryURL = URL(string: "https://api.fast.com/netflix/speedtest/v2?https=true&token=YXNkZmFzZGxmbnNkYWZoYXNkZmhrYWxm&urlCount=5")!
    private static let appleConfigURL = URL(string: "https://mensura.cdn-apple.com/api/v1/gm/config")!

    private static let transferWindow: TimeInterval = 8
    private static let probeCount = 12
    private static let probeWarmupCount = 2
    private static let minimumLatencySampleCount = 4
    private static let maxAllowedProbeFailures = 3
    private static let probeSpacingNanoseconds: UInt64 = 95_000_000
    private static let loadedProbeInitialDelayNanoseconds: UInt64 = 900_000_000
    private static let loadedProbeSpacingNanoseconds: UInt64 = 600_000_000
    private static let transferSampleNanoseconds: UInt64 = 75_000_000
    private static let transferUITickInterval: TimeInterval = Double(transferSampleNanoseconds) / 1_000_000_000
    private static let sliceCount = 20
    private static let transferSliceInterval: TimeInterval = transferWindow / Double(sliceCount)
    private static let liveWindowDuration: TimeInterval = 1.3
    static let streamCount = 4
    static let minimumSuccessfulStreams = 3
    static let maxConsecutiveStreamFailures = 3
    static let streamRetryDelayNanoseconds: UInt64 = 200_000_000
    private static let downloadRangeBytes = 128 * 1_024 * 1_024
    private static let uploadPayloadBytes = 8 * 1_024 * 1_024

    struct ServerCandidate: Sendable {
        var info: SpeedTestServerInfo
        let latencyURL: URL
        let sendRangeHeaderOnPing: Bool
        let downloadURLs: [URL]
        let uploadURLs: [URL]
        let requiresDedicatedSessions: Bool
    }

    private struct CloudflareMeta: Decodable {
        let colo: String?
        let country: String?
        let city: String?
        let asOrganization: String?
    }

    private struct FastDiscoveryResponse: Decodable {
        struct Client: Decodable {
            struct Location: Decodable {
                let city: String?
                let country: String?
            }
            let isp: String?
            let location: Location?
        }
        struct Target: Decodable {
            struct Location: Decodable {
                let city: String?
                let country: String?
            }
            let url: String
            let location: Location?
        }
        let client: Client?
        let targets: [Target]
    }

    private struct AppleEndpoints: Decodable {
        let smallDownload: URL
        let largeDownload: URL
        let upload: URL

        enum CodingKeys: String, CodingKey {
            case smallDownload = "small_https_download_url"
            case largeDownload = "large_https_download_url"
            case upload = "https_upload_url"
        }
    }

    private struct ThroughputSlice {
        var bytes: Double = 0
        var duration: TimeInterval = 0
    }

    private struct ThroughputCheckpoint {
        let timestamp: Date
        let totalBytes: Int64
    }

    static func runBenchmark(
        onProgress: @escaping @Sendable (SpeedTestProgress) async -> Void
    ) async throws -> SpeedTestResult {
        try Task.checkCancellation()
        try requireSpeedTestNetwork()

        await onProgress(.init(
            phase: .detecting,
            fraction: 0.1,
            detail: "Probing Cloudflare, Fast.com & Apple CDN"
        ))

        let candidates = await discoverAndRankCandidates(onProgress: onProgress)
        try Task.checkCancellation()
        guard !candidates.isEmpty else {
            throw SpeedTestFailure.serversUnavailable
        }

        let uploadPayload = randomPayload(count: uploadPayloadBytes)
        var lastError: Error = SpeedTestFailure.serversUnavailable

        for (index, candidate) in candidates.enumerated() {
            try Task.checkCancellation()
            try requireSpeedTestNetwork()

            if index > 0 {
                await onProgress(.init(
                    phase: .detecting,
                    fraction: 0.9,
                    detail: "Switching to \(candidate.info.displayName)…",
                    server: candidate.info
                ))
            }

            do {
                return try await executeBenchmark(
                    on: candidate,
                    uploadPayload: uploadPayload,
                    onProgress: onProgress
                )
            } catch is CancellationError {
                throw CancellationError()
            } catch let failure as SpeedTestFailure where failure == .networkUnavailable {
                throw failure
            } catch {
                if Task.isCancelled || (error as? URLError)?.code == .cancelled {
                    throw CancellationError()
                }
                lastError = error
            }
        }

        throw lastError
    }

    private static func executeBenchmark(
        on candidate: ServerCandidate,
        uploadPayload: Data,
        onProgress: @escaping @Sendable (SpeedTestProgress) async -> Void
    ) async throws -> SpeedTestResult {
        var serverInfo = candidate.info

        await onProgress(.init(
            phase: .ping,
            fraction: 0,
            detail: "Connected to \(serverInfo.displayName)",
            server: serverInfo
        ))

        let latency = try await measureLatency(
            url: candidate.latencyURL,
            sendRangeHeader: candidate.sendRangeHeaderOnPing,
            server: serverInfo,
            onProgress: onProgress
        )
        if let colo = latency.detectedColo, serverInfo.provider == "Cloudflare" {
            let resolved = describeCloudflareColo(colo)
            serverInfo = SpeedTestServerInfo(
                provider: serverInfo.provider,
                location: resolved.location,
                countryCode: resolved.countryCode ?? serverInfo.countryCode,
                host: serverInfo.host,
                ispName: serverInfo.ispName,
                clientLocation: serverInfo.clientLocation
            )
        }

        try Task.checkCancellation()
        await onProgress(.init(
            phase: .ping,
            fraction: 1,
            detail: "Latency measured",
            pingMs: latency.pingMs,
            jitterMs: latency.jitterMs,
            server: serverInfo
        ))

        let downloadMeasurement = try await measureTransfer(
            urls: candidate.downloadURLs,
            latencyURL: candidate.latencyURL,
            sendRangeHeaderOnPing: candidate.sendRangeHeaderOnPing,
            requiresDedicatedSessions: candidate.requiresDedicatedSessions,
            direction: .download,
            phase: .download,
            payload: nil,
            idlePingMs: latency.pingMs,
            jitterMs: latency.jitterMs,
            server: serverInfo,
            onProgress: onProgress
        )
        try requireSpeedTestNetwork()
        await onProgress(.init(
            phase: .download,
            fraction: 1,
            detail: "Testing download · 100%",
            currentMbps: downloadMeasurement.mbps,
            pingMs: latency.pingMs,
            jitterMs: latency.jitterMs,
            downloadLoadedPingMs: downloadMeasurement.loadedPingMs,
            elapsed: transferWindow,
            testDownMbps: downloadMeasurement.mbps,
            server: serverInfo
        ))

        let uploadMeasurement = try await measureTransfer(
            urls: candidate.uploadURLs,
            latencyURL: candidate.latencyURL,
            sendRangeHeaderOnPing: candidate.sendRangeHeaderOnPing,
            requiresDedicatedSessions: candidate.requiresDedicatedSessions,
            direction: .upload,
            phase: .upload,
            payload: uploadPayload,
            idlePingMs: latency.pingMs,
            jitterMs: latency.jitterMs,
            server: serverInfo,
            onProgress: onProgress
        )
        try requireSpeedTestNetwork()
        await onProgress(.init(
            phase: .upload,
            fraction: 1,
            detail: "Testing upload · 100%",
            currentMbps: uploadMeasurement.mbps,
            pingMs: latency.pingMs,
            jitterMs: latency.jitterMs,
            downloadLoadedPingMs: downloadMeasurement.loadedPingMs,
            uploadLoadedPingMs: uploadMeasurement.loadedPingMs,
            elapsed: transferWindow,
            testDownMbps: downloadMeasurement.mbps,
            testUpMbps: uploadMeasurement.mbps,
            server: serverInfo
        ))

        guard latency.pingMs.isFinite, latency.jitterMs.isFinite,
              downloadMeasurement.mbps.isFinite, uploadMeasurement.mbps.isFinite,
              latency.pingMs > 0, latency.jitterMs > 0,
              downloadMeasurement.mbps > 0, uploadMeasurement.mbps > 0 else {
            throw SpeedTestFailure.serversUnavailable
        }

        return SpeedTestResult(
            pingMs: latency.pingMs,
            jitterMs: latency.jitterMs,
            downloadMbps: downloadMeasurement.mbps,
            uploadMbps: uploadMeasurement.mbps,
            downloadLoadedPingMs: downloadMeasurement.loadedPingMs,
            uploadLoadedPingMs: uploadMeasurement.loadedPingMs,
            server: serverInfo
        )
    }

    // MARK: - Server Discovery & In-Country Ranking

    private static func discoverAndRankCandidates(
        onProgress: @escaping @Sendable (SpeedTestProgress) async -> Void
    ) async -> [ServerCandidate] {
        async let cfMetaTask = fetchCloudflareMeta()
        async let fastTask = fetchFastDiscovery()
        async let appleTask = fetchAppleEndpoints()

        let cfMeta = try? await cfMetaTask
        let fastDiscovery = try? await fastTask
        let appleEndpoints = try? await appleTask

        let clientCountry = (cfMeta?.country ?? fastDiscovery?.client?.location?.country)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .uppercased()
        let clientCity = cfMeta?.city ?? fastDiscovery?.client?.location?.city
        let clientLocation: String? = {
            switch (clientCity, clientCountry) {
            case let (city?, country?) where !city.isEmpty && !country.isEmpty:
                return "\(city), \(country)"
            case let (city?, _) where !city.isEmpty:
                return city
            case let (_, country?) where !country.isEmpty:
                return country
            default:
                return nil
            }
        }()
        let ispName = cfMeta?.asOrganization ?? fastDiscovery?.client?.isp

        var rawCandidates: [ServerCandidate] = []

        // 1. Cloudflare candidate (always available; colo resolved via /meta or cf-ray)
        let cfColo = cfMeta?.colo?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let cfLocationInfo = cfColo.map(describeCloudflareColo) ?? (location: "Auto Edge", countryCode: clientCountry)
        rawCandidates.append(ServerCandidate(
            info: SpeedTestServerInfo(
                provider: "Cloudflare",
                location: cfLocationInfo.location,
                countryCode: cfLocationInfo.countryCode,
                host: cloudflareDownloadURL.host,
                ispName: ispName,
                clientLocation: clientLocation
            ),
            latencyURL: cloudflarePingURL,
            sendRangeHeaderOnPing: false,
            downloadURLs: Array(repeating: cloudflareDownloadURL, count: streamCount),
            uploadURLs: Array(repeating: cloudflareUploadURL, count: streamCount),
            requiresDedicatedSessions: true
        ))

        // 2. Fast.com candidate (preferring in-country targets first)
        if let fastDiscovery {
            let validTargets = fastDiscovery.targets.compactMap { target -> (url: URL, city: String?, country: String?)? in
                guard let url = URL(string: target.url),
                      url.scheme?.lowercased() == "https",
                      let host = url.host?.lowercased(),
                      host != "api.fast.com",
                      !host.hasSuffix(".api.fast.com"),
                      rangeURL(for: url, byteCount: downloadRangeBytes) != nil else { return nil }
                return (url, target.location?.city, target.location?.country?.uppercased())
            }
            if !validTargets.isEmpty {
                let prioritized: [(url: URL, city: String?, country: String?)]
                if let clientCountry, !clientCountry.isEmpty {
                    let inCountry = validTargets.filter { $0.country == clientCountry }
                    let others = validTargets.filter { $0.country != clientCountry }
                    prioritized = inCountry + others
                } else {
                    prioritized = validTargets
                }
                let primary = prioritized[0]
                let fastLoc: String = {
                    switch (primary.city, primary.country) {
                    case let (city?, country?) where !city.isEmpty && !country.isEmpty:
                        return "\(city), \(country)"
                    case let (city?, _) where !city.isEmpty:
                        return city
                    case let (_, country?) where !country.isEmpty:
                        return country
                    default:
                        return "Open Connect"
                    }
                }()
                let downloadURLs = prioritized.compactMap { rangeURL(for: $0.url, byteCount: downloadRangeBytes) }
                let uploadURLs = prioritized.map(\.url)
                if let ping = pingURL(for: primary.url), !downloadURLs.isEmpty {
                    rawCandidates.append(ServerCandidate(
                        info: SpeedTestServerInfo(
                            provider: "Fast.com",
                            location: fastLoc,
                            countryCode: primary.country,
                            host: primary.url.host,
                            ispName: ispName,
                            clientLocation: clientLocation
                        ),
                        latencyURL: ping,
                        sendRangeHeaderOnPing: true,
                        downloadURLs: parallelStreams(from: downloadURLs),
                        uploadURLs: parallelStreams(from: uploadURLs),
                        requiresDedicatedSessions: Set(downloadURLs.compactMap(\.host)).count < streamCount
                    ))
                }
            }
        }

        // 3. Apple CDN fallback candidate
        if let appleEndpoints, let applePing = pingURL(for: appleEndpoints.smallDownload) {
            rawCandidates.append(ServerCandidate(
                info: SpeedTestServerInfo(
                    provider: "Apple CDN",
                    location: "Auto",
                    countryCode: nil,
                    host: appleEndpoints.largeDownload.host,
                    ispName: ispName,
                    clientLocation: clientLocation
                ),
                latencyURL: applePing,
                sendRangeHeaderOnPing: true,
                downloadURLs: Array(repeating: appleEndpoints.largeDownload, count: streamCount),
                uploadURLs: Array(repeating: appleEndpoints.upload, count: streamCount),
                requiresDedicatedSessions: true
            ))
        }

        await onProgress(.init(
            phase: .detecting,
            fraction: 0.45,
            detail: "Comparing latency across \(rawCandidates.count) servers…"
        ))

        // Quick parallel probe to rank by lowest RTT (with mild preference for in-country match)
        let probed: [(candidate: ServerCandidate, rttMs: Double)] = await withTaskGroup(
            of: (ServerCandidate, Double)?.self
        ) { group in
            for candidate in rawCandidates {
                group.addTask {
                    await quickProbeCandidate(candidate)
                }
            }
            var results: [(ServerCandidate, Double)] = []
            for await item in group {
                if let item { results.append(item) }
            }
            return results
        }

        guard !probed.isEmpty else {
            return rawCandidates
        }

        let ranked = rankProbedCandidates(probed, clientCountry: clientCountry)
        if let best = ranked.first {
            await onProgress(.init(
                phase: .detecting,
                fraction: 1.0,
                detail: "Selected \(best.info.displayName)",
                server: best.info
            ))
        }
        return ranked
    }

    static func rankProbedCandidates(
        _ probed: [(candidate: ServerCandidate, rttMs: Double)],
        clientCountry: String?
    ) -> [ServerCandidate] {
        let normalizedCountry = clientCountry?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        return probed.sorted { lhs, rhs in
            let lhsLocal = normalizedCountry != nil && lhs.candidate.info.countryCode?.uppercased() == normalizedCountry
            let rhsLocal = normalizedCountry != nil && rhs.candidate.info.countryCode?.uppercased() == normalizedCountry
            let lhsScore = lhs.rttMs - (lhsLocal ? 5.0 : 0.0)
            let rhsScore = rhs.rttMs - (rhsLocal ? 5.0 : 0.0)
            return lhsScore < rhsScore
        }.map(\.candidate)
    }

    private static func quickProbeCandidate(_ candidate: ServerCandidate) async -> (ServerCandidate, Double)? {
        let probeSession = LatencyProbeSession()
        defer { probeSession.finish() }
        var updated = candidate
        var rtts: [Double] = []

        for attempt in 0..<3 {
            guard !Task.isCancelled else { return nil }
            let url = cacheBustedURL(candidate.latencyURL)
            if let sample = try? await probeSession.probe(url, sendRangeHeader: candidate.sendRangeHeaderOnPing) {
                if let colo = sample.cfRayColo, updated.info.provider == "Cloudflare" {
                    let resolved = describeCloudflareColo(colo)
                    updated.info = SpeedTestServerInfo(
                        provider: updated.info.provider,
                        location: resolved.location,
                        countryCode: resolved.countryCode ?? updated.info.countryCode,
                        host: updated.info.host,
                        ispName: updated.info.ispName,
                        clientLocation: updated.info.clientLocation
                    )
                }
                if let rtt = sample.rttMs, rtt.isFinite, rtt > 0, (attempt > 0 || sample.reusedConnection) {
                    rtts.append(rtt)
                }
            }
        }
        guard let minRTT = rtts.min() else { return nil }
        return (updated, minRTT)
    }

    private static func fetchCloudflareMeta() async throws -> CloudflareMeta {
        try requireSpeedTestNetwork()
        var request = URLRequest(url: cacheBustedURL(cloudflareMetaURL))
        request.timeoutInterval = 4
        request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        let configuration = URLSessionConfiguration.ephemeral
        configuration.allowsCellularAccess = false
        configuration.waitsForConnectivity = false
        configuration.urlCache = nil
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw SpeedTestFailure.serversUnavailable
        }
        return try JSONDecoder().decode(CloudflareMeta.self, from: data)
    }

    private static func fetchFastDiscovery() async throws -> FastDiscoveryResponse {
        try requireSpeedTestNetwork()
        var request = URLRequest(url: fastDiscoveryURL)
        request.timeoutInterval = 6
        request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        let configuration = URLSessionConfiguration.ephemeral
        configuration.allowsCellularAccess = false
        configuration.waitsForConnectivity = false
        configuration.urlCache = nil
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw SpeedTestFailure.serversUnavailable
        }
        return try JSONDecoder().decode(FastDiscoveryResponse.self, from: data)
    }

    private static func fetchAppleEndpoints() async throws -> AppleEndpoints {
        try requireSpeedTestNetwork()
        var request = URLRequest(url: appleConfigURL)
        request.timeoutInterval = 6
        request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        let configuration = URLSessionConfiguration.ephemeral
        configuration.allowsCellularAccess = false
        configuration.waitsForConnectivity = false
        configuration.urlCache = nil
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw SpeedTestFailure.serversUnavailable
        }
        return try JSONDecoder().decode(AppleEndpoints.self, from: data)
    }

    // MARK: - Latency Measurement

    private static func measureLatency(
        url: URL,
        sendRangeHeader: Bool,
        server: SpeedTestServerInfo,
        onProgress: @escaping @Sendable (SpeedTestProgress) async -> Void
    ) async throws -> (pingMs: Double, jitterMs: Double, detectedColo: String?) {
        let probeSession = LatencyProbeSession()
        defer { probeSession.finish() }

        var samples: [LatencyProbeSample] = []
        var failureCount = 0
        var detectedColo: String?

        for index in 0..<probeCount {
            try Task.checkCancellation()
            try requireSpeedTestNetwork()
            do {
                let sample = try await probeSession.probe(
                    cacheBustedURL(url),
                    sendRangeHeader: sendRangeHeader
                )
                if let colo = sample.cfRayColo { detectedColo = colo }
                samples.append(sample)
            } catch {
                if Task.isCancelled {
                    throw CancellationError()
                }
                failureCount += 1
                if failureCount > maxAllowedProbeFailures {
                    throw SpeedTestFailure.latencyFailed
                }
            }

            let warmSamples = Array(samples.dropFirst(min(probeWarmupCount, samples.count)))
            let runningStats = Self.latencyStats(from: warmSamples)
            await onProgress(.init(
                phase: .ping,
                fraction: Double(index + 1) / Double(probeCount),
                detail: "Probing latency · \(index + 1)/\(probeCount)",
                pingMs: runningStats?.pingMs,
                jitterMs: runningStats?.jitterMs,
                server: server
            ))
            if index < probeCount - 1 {
                try await Task.sleep(nanoseconds: probeSpacingNanoseconds)
            }
        }

        let warmSamples = Array(samples.dropFirst(min(probeWarmupCount, samples.count)))
        guard let stats = Self.latencyStats(from: warmSamples),
              let jitterMs = stats.jitterMs else {
            throw SpeedTestFailure.latencyFailed
        }
        return (stats.pingMs, jitterMs, detectedColo)
    }

    static func latencyStats(from warmSamples: [LatencyProbeSample]) -> (pingMs: Double, jitterMs: Double?)? {
        let chronologicalRTTs = warmSamples.compactMap { sample -> Double? in
            guard sample.reusedConnection,
                  let rttMs = sample.rttMs,
                  rttMs.isFinite,
                  rttMs > 0 else { return nil }
            return rttMs
        }
        guard chronologicalRTTs.count >= minimumLatencySampleCount else { return nil }
        let sortedRTTs = chronologicalRTTs.sorted()
        let pingIndex = min(sortedRTTs.count - 1, Int(floor(Double(sortedRTTs.count - 1) * 0.25)))
        let pingMs = sortedRTTs[pingIndex]
        let consecutiveDeltas = zip(chronologicalRTTs, chronologicalRTTs.dropFirst())
            .map { abs($1 - $0) }
            .sorted()
        let jitterMs: Double?
        if consecutiveDeltas.isEmpty {
            jitterMs = nil
        } else {
            let retainedCount = max(1, Int(floor(Double(consecutiveDeltas.count) * 0.8)))
            jitterMs = max(
                0.2,
                consecutiveDeltas.prefix(retainedCount).reduce(0, +) / Double(retainedCount)
            )
        }
        return (pingMs, jitterMs)
    }

    // MARK: - Transfer & Loaded Latency Measurement

    private static func measureTransfer(
        urls: [URL],
        latencyURL: URL,
        sendRangeHeaderOnPing: Bool,
        requiresDedicatedSessions: Bool,
        direction: TransferDirection,
        phase: SpeedTestPhase,
        payload: Data?,
        idlePingMs: Double,
        jitterMs: Double,
        server: SpeedTestServerInfo,
        onProgress: @escaping @Sendable (SpeedTestProgress) async -> Void
    ) async throws -> (mbps: Double, loadedPingMs: Double?) {
        guard urls.count == streamCount,
              direction == .download ? payload == nil : payload != nil else {
            throw phase == .download ? SpeedTestFailure.downloadFailed : SpeedTestFailure.uploadFailed
        }

        let sessions: [HTTPTransferSession] = requiresDedicatedSessions
            ? (0..<streamCount).map { _ in HTTPTransferSession() }
            : [HTTPTransferSession()]
        let loadedProbeSession = LatencyProbeSession()
        let loadedLatency = LoadedLatencyRecorder()
        let totalBytes = LockedCounter()
        let failedStreams = LockedCounter()
        let start = Date()
        let deadline = start.addingTimeInterval(transferWindow)
        var slices = Array(repeating: ThroughputSlice(), count: sliceCount)
        var samples: [Double] = []
        samples.reserveCapacity(sliceCount)
        var checkpoints = [ThroughputCheckpoint(timestamp: start, totalBytes: 0)]
        checkpoints.reserveCapacity(24)
        var previousBytes = totalBytes.total
        var previousSampleTime = start

        defer {
            sessions.forEach {
                $0.cancelAll()
                $0.finish()
            }
            loadedProbeSession.cancelAll()
            loadedProbeSession.finish()
        }

        // Background loaded-latency probe task while transfer saturates the link
        let loadedProbeTask = Task {
            await recordLoadedLatency(
                url: latencyURL,
                sendRangeHeader: sendRangeHeaderOnPing,
                until: deadline,
                session: loadedProbeSession,
                recorder: loadedLatency
            )
        }

        let outcomes = await withTaskCancellationHandler {
            await withTaskGroup(of: TransferWorkerResult.self) { group in
                for (streamIdx, url) in urls.enumerated() {
                    let workerSession = sessions[streamIdx % sessions.count]
                    let streamBytes = LockedCounter()
                    group.addTask {
                        let isHealthy = await runTransferStream(until: deadline) {
                            try requireSpeedTestNetwork()
                            let requestURL = cacheBustedURL(url)
                            switch direction {
                            case .download:
                                return try await workerSession.download(requestURL, counters: [totalBytes, streamBytes])
                            case .upload:
                                guard let payload else { throw SpeedTestFailure.uploadFailed }
                                return try await workerSession.upload(requestURL, body: payload, counters: [totalBytes, streamBytes])
                            }
                        }
                        if !isHealthy { failedStreams.add(1) }
                        return TransferWorkerResult(bytes: streamBytes.total, failed: !isHealthy)
                    }
                }

                await onProgress(.init(
                    phase: phase,
                    fraction: 0,
                    detail: phase == .download ? "Testing download · 0%" : "Testing upload · 0%",
                    pingMs: idlePingMs,
                    jitterMs: jitterMs,
                    elapsed: 0,
                    server: server
                ))

                var tickIndex = 1
                while previousSampleTime < deadline {
                    let tickDeadline = min(
                        start.addingTimeInterval(Double(tickIndex) * Double(transferSampleNanoseconds) / 1_000_000_000),
                        deadline
                    )
                    let wait = tickDeadline.timeIntervalSinceNow
                    if wait > 0 {
                        try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
                    }
                    do {
                        try Task.checkCancellation()
                        try requireSpeedTestNetwork()
                    } catch {
                        loadedProbeTask.cancel()
                        loadedProbeSession.cancelAll()
                        group.cancelAll()
                        sessions.forEach { $0.cancelAll() }
                        var results: [TransferWorkerResult] = []
                        for await result in group { results.append(result) }
                        return results
                    }
                    // Too few streams are left for a valid result, so move on to the next server.
                    if !canStillFinish(failedStreams: Int(failedStreams.total)) { break }

                    let now = Date()
                    let sampleEnd = min(now, deadline)
                    let elapsed = min(transferWindow, max(0, sampleEnd.timeIntervalSince(start)))
                    let currentBytes = totalBytes.total
                    let deltaBytes = max(Int64.zero, currentBytes - previousBytes)
                    Self.accumulateSliceSamples(
                        deltaBytes: deltaBytes,
                        from: previousSampleTime,
                        to: sampleEnd,
                        transferStart: start,
                        slices: &slices
                    )
                    let checkpoint = ThroughputCheckpoint(timestamp: sampleEnd, totalBytes: currentBytes)
                    checkpoints.append(checkpoint)

                    let completeSliceCount = elapsed >= transferWindow
                        ? sliceCount
                        : min(sliceCount, Int(floor(elapsed / transferSliceInterval)))
                    if samples.count < completeSliceCount {
                        for index in samples.count..<completeSliceCount {
                            let slice = slices[index]
                            guard slice.duration > 0 else { break }
                            samples.append(slice.bytes * 8 / (slice.duration * 1_000_000))
                        }
                    }

                    var liveMbps = 0.0
                    if currentBytes > 0 {
                        let windowStart = max(start, sampleEnd.addingTimeInterval(-liveWindowDuration))
                        let elapsedWindowSeconds = sampleEnd.timeIntervalSince(windowStart)
                        let startBytes: Double
                        if windowStart == start {
                            startBytes = 0
                        } else {
                            startBytes = Self.interpolatedBytes(at: windowStart, checkpoints: checkpoints) ?? 0
                        }
                        let wideDt = max(0.25, elapsedWindowSeconds)
                        liveMbps = max(0, (Double(currentBytes) - startBytes) * 8 / (wideDt * 1_000_000))
                    }

                    let fraction = min(0.99, elapsed / transferWindow)
                    let percent = min(99, max(0, Int(floor(fraction * 100))))
                    if fraction >= 0.45, samples.count >= 6,
                       let runningMean = Self.trimmedMean(of: samples) {
                        let blend = min(0.85, ((fraction - 0.45) / 0.55) * 0.85)
                        liveMbps = liveMbps * (1 - blend) + runningMean * blend
                    }
                    if samples.count == sliceCount,
                       let exactFinalMean = Self.trimmedMean(of: samples) {
                        liveMbps = exactFinalMean
                    }
                    let detail = phase == .download
                        ? "Testing download · \(percent)%"
                        : "Testing upload · \(percent)%"
                    let currentLoaded = loadedLatency.medianMs
                    await onProgress(.init(
                        phase: phase,
                        fraction: fraction,
                        detail: detail,
                        currentMbps: liveMbps,
                        pingMs: idlePingMs,
                        jitterMs: jitterMs,
                        downloadLoadedPingMs: phase == .download ? currentLoaded : nil,
                        uploadLoadedPingMs: phase == .upload ? currentLoaded : nil,
                        elapsed: elapsed,
                        server: server
                    ))
                    previousBytes = currentBytes
                    previousSampleTime = sampleEnd
                    tickIndex = max(
                        tickIndex + 1,
                        Int(floor(elapsed / transferUITickInterval)) + 1
                    )
                    let historyCutoff = sampleEnd.addingTimeInterval(-(liveWindowDuration + transferUITickInterval))
                    while checkpoints.count > 2, checkpoints[1].timestamp < historyCutoff {
                        checkpoints.removeFirst()
                    }
                }

                loadedProbeTask.cancel()
                loadedProbeSession.cancelAll()
                group.cancelAll()
                sessions.forEach { $0.cancelAll() }
                var results: [TransferWorkerResult] = []
                for await result in group { results.append(result) }
                return results
            }
        } onCancel: {
            loadedProbeTask.cancel()
            loadedProbeSession.cancelAll()
            sessions.forEach { $0.cancelAll() }
        }
        // A probe still waiting when the transfer ended is recorded as it is cancelled.
        await loadedProbeTask.value

        try Task.checkCancellation()
        try requireSpeedTestNetwork()
        let expectedDirectionFailure = phase == .download
            ? SpeedTestFailure.downloadFailed
            : SpeedTestFailure.uploadFailed
        let healthyStreamCount = outcomes.filter { !$0.failed && $0.bytes > 0 }.count
        guard totalBytes.total > 0,
              healthyStreamCount >= minimumSuccessfulStreams,
              samples.count == sliceCount else {
            throw expectedDirectionFailure
        }

        guard let result = Self.trimmedMean(of: samples),
              result.isFinite, result > 0 else {
            throw expectedDirectionFailure
        }
        return (result, loadedLatency.medianMs)
    }

    /// Keeps one stream transferring until the deadline, reconnecting when a request drops.
    /// Returns false if the stream gave up: the server refused it, or it kept failing.
    static func runTransferStream(
        until deadline: Date,
        retryDelayNanoseconds: UInt64 = SpeedTestEngine.streamRetryDelayNanoseconds,
        transfer: @Sendable () async throws -> Int64
    ) async -> Bool {
        var consecutiveFailures = 0
        while Date() < deadline && !Task.isCancelled {
            do {
                guard try await transfer() > 0 else { throw URLError(.zeroByteResource) }
                consecutiveFailures = 0
            } catch {
                if Task.isCancelled || Date() >= deadline { break }
                if let rejection = error as? TransferRejection, rejection.isPermanent { return false }
                consecutiveFailures += 1
                guard consecutiveFailures < maxConsecutiveStreamFailures else { return false }
                try? await Task.sleep(nanoseconds: retryDelayNanoseconds * UInt64(consecutiveFailures))
            }
        }
        return true
    }

    static func canStillFinish(failedStreams: Int) -> Bool {
        streamCount - failedStreams >= minimumSuccessfulStreams
    }

    /// Samples latency on its own connection while the transfer saturates the link.
    private static func recordLoadedLatency(
        url: URL,
        sendRangeHeader: Bool,
        until deadline: Date,
        session: LatencyProbeSession,
        recorder: LoadedLatencyRecorder
    ) async {
        try? await Task.sleep(nanoseconds: loadedProbeInitialDelayNanoseconds)
        guard !Task.isCancelled else { return }
        // Warm up the dedicated connection once
        _ = try? await session.probe(cacheBustedURL(url), sendRangeHeader: sendRangeHeader)
        while Date() < deadline && !Task.isCancelled {
            let sentAt = Date()
            do {
                let sample = try await session.probe(cacheBustedURL(url), sendRangeHeader: sendRangeHeader)
                if let rttMs = sample.rttMs { recorder.add(rttMs) }
            } catch {
                recorder.addUnanswered(waitedMs: Date().timeIntervalSince(sentAt) * 1_000, error: error)
            }
            if Date() >= deadline || Task.isCancelled { break }
            try? await Task.sleep(nanoseconds: loadedProbeSpacingNanoseconds)
        }
    }

    private static func accumulateSliceSamples(
        deltaBytes: Int64,
        from intervalStart: Date,
        to intervalEnd: Date,
        transferStart: Date,
        slices: inout [ThroughputSlice]
    ) {
        let totalDuration = intervalEnd.timeIntervalSince(intervalStart)
        guard totalDuration > 0 else { return }
        var cursor = intervalStart
        while cursor < intervalEnd {
            let elapsed = max(0, cursor.timeIntervalSince(transferStart))
            let index = min(sliceCount - 1, max(0, Int(floor((elapsed + 0.000_001) / transferSliceInterval))))
            let sliceEnd = transferStart.addingTimeInterval(Double(index + 1) * transferSliceInterval)
            let segmentEnd = min(intervalEnd, sliceEnd)
            let segmentDuration = segmentEnd.timeIntervalSince(cursor)
            guard segmentDuration > 0 else { break }
            let byteShare = segmentDuration / totalDuration
            slices[index].bytes += Double(deltaBytes) * byteShare
            slices[index].duration += segmentDuration
            cursor = segmentEnd
        }
    }

    static func trimmedMean(of samples: [Double]) -> Double? {
        guard !samples.isEmpty else { return nil }
        let sorted = samples.sorted()
        let discardLow = Int(floor(Double(sorted.count) * 0.30))
        let discardHigh = Int(floor(Double(sorted.count) * 0.10))
        let retained = sorted.dropFirst(discardLow).dropLast(discardHigh)
        guard !retained.isEmpty else { return nil }
        return retained.reduce(0, +) / Double(retained.count)
    }

    private static func interpolatedBytes(at timestamp: Date, checkpoints: [ThroughputCheckpoint]) -> Double? {
        guard checkpoints.count >= 2,
              let afterIndex = checkpoints.firstIndex(where: { $0.timestamp >= timestamp }),
              afterIndex > 0 else { return nil }
        let before = checkpoints[afterIndex - 1]
        let after = checkpoints[afterIndex]
        let interval = after.timestamp.timeIntervalSince(before.timestamp)
        guard interval > 0 else { return Double(before.totalBytes) }
        let fraction = min(1, max(0, timestamp.timeIntervalSince(before.timestamp) / interval))
        return Double(before.totalBytes) + Double(after.totalBytes - before.totalBytes) * fraction
    }

    // MARK: - URL, Colo & Payload Helpers

    static func describeCloudflareColo(_ code: String) -> (location: String, countryCode: String?) {
        let upper = code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard let entry = cloudflareColoMap[upper] else {
            return (upper.isEmpty ? "Auto Edge" : upper, nil)
        }
        return ("\(entry.city), \(entry.country) (\(upper))", entry.country)
    }

    private static let cloudflareColoMap: [String: (city: String, country: String)] = [
        // West, East, North & Southern Africa
        "ACC": ("Accra", "GH"),
        "LOS": ("Lagos", "NG"),
        "ABJ": ("Abidjan", "CI"),
        "DKR": ("Dakar", "SN"),
        "JNB": ("Johannesburg", "ZA"),
        "CPT": ("Cape Town", "ZA"),
        "DUR": ("Durban", "ZA"),
        "NBO": ("Nairobi", "KE"),
        "MBA": ("Mombasa", "KE"),
        "DAR": ("Dar es Salaam", "TZ"),
        "KGL": ("Kigali", "RW"),
        "EBB": ("Kampala", "UG"),
        "CAI": ("Cairo", "EG"),
        "CMN": ("Casablanca", "MA"),
        "TUN": ("Tunis", "TN"),
        "ALG": ("Algiers", "DZ"),
        "LAD": ("Luanda", "AO"),
        "MRU": ("Port Louis", "MU"),
        // Major Europe / Middle East / Americas hubs
        "LHR": ("London", "GB"),
        "MAN": ("Manchester", "GB"),
        "AMS": ("Amsterdam", "NL"),
        "FRA": ("Frankfurt", "DE"),
        "MRS": ("Marseille", "FR"),
        "CDG": ("Paris", "FR"),
        "MAD": ("Madrid", "ES"),
        "LIS": ("Lisbon", "PT"),
        "MXP": ("Milan", "IT"),
        "ZRH": ("Zurich", "CH"),
        "DXB": ("Dubai", "AE"),
        "IAD": ("Ashburn", "US"),
        "EWR": ("Newark", "US"),
        "MIA": ("Miami", "US"),
        "ORD": ("Chicago", "US"),
        "SJC": ("San Jose", "US"),
        "LAX": ("Los Angeles", "US"),
        "SIN": ("Singapore", "SG")
    ]

    private static func cacheBustedURL(_ url: URL) -> URL {
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return url
        }
        let nonce = String(UUID().uuidString.prefix(8))
        var items = (components.queryItems ?? []).filter { $0.name != "cb" }
        items.append(URLQueryItem(name: "cb", value: nonce))
        components.queryItems = items
        return components.url ?? url
    }

    private static func pingURL(for base: URL) -> URL? {
        if let range = rangeURL(for: base, byteCount: 1) {
            return range
        }
        guard var components = URLComponents(url: base, resolvingAgainstBaseURL: false),
              components.scheme?.lowercased() == "https" else { return nil }
        components.queryItems = (components.queryItems ?? []) + [URLQueryItem(name: "bytes", value: "1")]
        return components.url
    }

    private static func rangeURL(for base: URL, byteCount: Int) -> URL? {
        guard var components = URLComponents(url: base, resolvingAgainstBaseURL: false),
              components.scheme?.lowercased() == "https",
              components.path.hasSuffix("/speedtest") else { return nil }
        components.path += "/range/0-\(max(0, byteCount - 1))"
        return components.url
    }

    private static func parallelStreams(from urls: [URL]) -> [URL] {
        guard !urls.isEmpty else { return [] }
        return (0..<streamCount).map { urls[$0 % urls.count] }
    }

    private static func randomPayload(count: Int) -> Data {
        var data = Data(count: count)
        let status = data.withUnsafeMutableBytes { rawBuffer -> OSStatus in
            guard let base = rawBuffer.baseAddress else { return errSecParam }
            return SecRandomCopyBytes(kSecRandomDefault, count, base)
        }
        if status == errSecSuccess {
            return data
        }
        data.withUnsafeMutableBytes { rawBuffer in
            guard let bytes = rawBuffer.bindMemory(to: UInt8.self).baseAddress else { return }
            var generator = SystemRandomNumberGenerator()
            for index in 0..<count {
                bytes[index] = UInt8.random(in: UInt8.min...UInt8.max, using: &generator)
            }
        }
        return data
    }

    private static func requireSpeedTestNetwork() throws {
        guard NetworkMonitor.shared.speedTestAllowed else {
            throw SpeedTestFailure.networkUnavailable
        }
    }
}
