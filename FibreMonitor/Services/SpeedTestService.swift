import Foundation

struct SpeedTestResult: Equatable, Sendable {
    let pingMs: Double
    let jitterMs: Double
    let downloadMbps: Double
    let uploadMbps: Double

    var downMbps: Double { downloadMbps }
    var upMbps: Double { uploadMbps }
}

public struct SpeedTestRecord: Codable, Identifiable, Equatable {
    public let id: UUID
    public let timestamp: Date
    public let pingMs: Double
    public let jitterMs: Double
    public let downMbps: Double
    public let upMbps: Double

    public init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        pingMs: Double,
        jitterMs: Double,
        downMbps: Double,
        upMbps: Double
    ) {
        self.id = id
        self.timestamp = timestamp
        self.pingMs = pingMs
        self.jitterMs = jitterMs
        self.downMbps = downMbps
        self.upMbps = upMbps
    }

    private enum CodingKeys: String, CodingKey {
        case id, timestamp, pingMs, jitterMs, downMbps, upMbps
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? values.decode(UUID.self, forKey: .id)) ?? UUID()
        timestamp = (try? values.decode(Date.self, forKey: .timestamp)) ?? .distantPast
        pingMs = try values.decode(Double.self, forKey: .pingMs)
        jitterMs = try values.decode(Double.self, forKey: .jitterMs)
        downMbps = try values.decode(Double.self, forKey: .downMbps)
        upMbps = try values.decode(Double.self, forKey: .upMbps)
    }

    var result: SpeedTestResult {
        SpeedTestResult(pingMs: pingMs, jitterMs: jitterMs, downloadMbps: downMbps, uploadMbps: upMbps)
    }
}

enum SpeedTestPhase: String, Equatable, Sendable {
    case idle = "Ready"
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
    var testDownMbps: Double?
    var testUpMbps: Double?
    var fraction: Double
    var detail: String
    var elapsed: TimeInterval?

    var currentMbps: Double? {
        switch phase {
        case .download: liveDownKbps / 1_000
        case .upload: liveUpKbps / 1_000
        case .idle, .ping: nil
        }
    }

    init(
        phase: SpeedTestPhase,
        fraction: Double = 0,
        detail: String = "",
        currentMbps: Double? = nil,
        pingMs: Double? = nil,
        jitterMs: Double? = nil,
        elapsed: TimeInterval? = nil,
        liveDownKbps: Double = 0,
        liveUpKbps: Double = 0,
        testDownMbps: Double? = nil,
        testUpMbps: Double? = nil
    ) {
        self.phase = phase
        self.fraction = fraction
        self.detail = detail
        self.pingMs = pingMs
        self.jitterMs = jitterMs
        self.elapsed = elapsed
        self.liveDownKbps = phase == .download ? (currentMbps ?? 0) * 1_000 : liveDownKbps
        self.liveUpKbps = phase == .upload ? (currentMbps ?? 0) * 1_000 : liveUpKbps
        self.testDownMbps = testDownMbps
        self.testUpMbps = testUpMbps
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

private final class TransferByteCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var bytes: Int64 = 0

    func add(_ value: Int64) {
        guard value > 0 else { return }
        lock.lock()
        bytes += value
        lock.unlock()
    }

    var total: Int64 {
        lock.lock()
        defer { lock.unlock() }
        return bytes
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
}

private final class LatencyProbeSession: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private struct PendingProbe {
        let continuation: CheckedContinuation<LatencyProbeSample, Error>
        var response: HTTPURLResponse?
        var metrics: URLSessionTaskMetrics?
    }

    private let lock = NSLock()
    private var pending: [Int: PendingProbe] = [:]
    private var activeTasks: [Int: URLSessionTask] = [:]

    private lazy var session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.allowsCellularAccess = false
        configuration.waitsForConnectivity = false
        configuration.httpMaximumConnectionsPerHost = 1
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = 5
        configuration.timeoutIntervalForResource = 7
        return URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
    }()

    override init() {
        super.init()
        _ = session
    }

    deinit {
        session.invalidateAndCancel()
    }

    func probe(_ url: URL) async throws -> LatencyProbeSample {
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.httpBody = nil
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 5
        request.setValue("bytes=0-0", forHTTPHeaderField: "Range")
        request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
        let taskBox = URLSessionTaskBox()

        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<LatencyProbeSample, Error>) in
                let task = session.dataTask(with: request)
                taskBox.set(task)
                register(task, continuation: continuation)
                task.resume()
            }
        } onCancel: {
            taskBox.cancel()
        }
    }

    func finish() {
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

        guard let transaction = probe.metrics?.transactionMetrics.last,
              let requestStart = transaction.requestStartDate,
              let responseStart = transaction.responseStartDate else {
            probe.continuation.resume(returning: LatencyProbeSample(rttMs: nil, reusedConnection: false))
            return
        }

        let rawRTT = responseStart.timeIntervalSince(requestStart) * 1_000
        guard rawRTT.isFinite, rawRTT > 0 else {
            probe.continuation.resume(returning: LatencyProbeSample(rttMs: nil, reusedConnection: transaction.isReusedConnection))
            return
        }

        let timingResponse = transaction.response as? HTTPURLResponse ?? response
        let serverDuration = Self.serverTimingDurationMilliseconds(in: timingResponse)
        let removedDuration = min(max(0, serverDuration), rawRTT * 0.70)
        let correctedRTT = max(1.0, rawRTT - removedDuration)
        probe.continuation.resume(returning: LatencyProbeSample(
            rttMs: correctedRTT,
            reusedConnection: transaction.isReusedConnection
        ))
    }

    private func register(
        _ task: URLSessionTask,
        continuation: CheckedContinuation<LatencyProbeSample, Error>
    ) {
        lock.lock()
        pending[task.taskIdentifier] = PendingProbe(continuation: continuation)
        activeTasks[task.taskIdentifier] = task
        lock.unlock()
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
}

private enum TransferDirection: Equatable, Sendable {
    case download
    case upload
}

private struct TransferWorkerResult: Sendable {
    let bytes: Int64
    let failed: Bool
}

private final class HTTPTransferSession: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private struct PendingTransfer {
        let continuation: CheckedContinuation<Int64, Error>
        let direction: TransferDirection
        let counters: [TransferByteCounter]
        var response: HTTPURLResponse?
        var transferredBytes: Int64 = 0
    }

    private let lock = NSLock()
    private var pending: [Int: PendingTransfer] = [:]
    private var activeTasks: [Int: URLSessionTask] = [:]

    private lazy var session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.allowsCellularAccess = false
        configuration.waitsForConnectivity = false
        configuration.httpMaximumConnectionsPerHost = 8
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        configuration.timeoutIntervalForRequest = 14
        configuration.timeoutIntervalForResource = 18
        return URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
    }()

    override init() {
        super.init()
        _ = session
    }

    deinit {
        session.invalidateAndCancel()
    }

    func download(_ url: URL, counters: [TransferByteCounter]) async throws -> Int64 {
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        request.timeoutInterval = 14
        request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
        request.setValue("identity", forHTTPHeaderField: "Accept-Encoding")
        return try await perform(request, body: nil, direction: .download, counters: counters)
    }

    func upload(_ url: URL, body: Data, counters: [TransferByteCounter]) async throws -> Int64 {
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
            transfer.continuation.resume(throwing: transfer.direction == .download
                ? SpeedTestFailure.downloadFailed
                : SpeedTestFailure.uploadFailed)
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
        counters: [TransferByteCounter]
    ) async throws -> Int64 {
        let task: URLSessionTask
        switch direction {
        case .download:
            task = session.dataTask(with: request)
        case .upload:
            guard let body else { throw SpeedTestFailure.uploadFailed }
            task = session.uploadTask(with: request, from: body)
        }
        let taskBox = URLSessionTaskBox()

        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Int64, Error>) in
                taskBox.set(task)
                register(task, continuation: continuation, direction: direction, counters: counters)
                task.resume()
            }
        } onCancel: {
            taskBox.cancel()
        }
    }

    private func register(
        _ task: URLSessionTask,
        continuation: CheckedContinuation<Int64, Error>,
        direction: TransferDirection,
        counters: [TransferByteCounter]
    ) {
        lock.lock()
        pending[task.taskIdentifier] = PendingTransfer(
            continuation: continuation,
            direction: direction,
            counters: counters
        )
        activeTasks[task.taskIdentifier] = task
        lock.unlock()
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
    private static let discoveryURL = URL(string: "https://api.fast.com/netflix/speedtest/v2?https=true&token=YXNkZmFzZGxmbnNkYWZoYXNkZmhrYWxm&urlCount=5")!
    private static let appleConfigURL = URL(string: "https://mensura.cdn-apple.com/api/v1/gm/config")!
    private static let transferWindow: TimeInterval = 8
    private static let probeCount = 10
    private static let probeWarmupCount = 2
    private static let minimumLatencySampleCount = 4
    private static let probeSpacingNanoseconds: UInt64 = 110_000_000
    private static let transferSampleNanoseconds: UInt64 = 75_000_000
    private static let transferUITickInterval: TimeInterval = Double(transferSampleNanoseconds) / 1_000_000_000
    private static let sliceCount = 20
    private static let transferSliceInterval: TimeInterval = transferWindow / Double(sliceCount)
    private static let liveWindowDuration: TimeInterval = 1.3
    private static let streamCount = 4
    private static let downloadRangeBytes = 128 * 1_024 * 1_024
    private static let uploadPayloadBytes = 8 * 1_024 * 1_024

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

        async let fastTargetsTask = fetchFastTargets()
        async let appleEndpointsTask = fetchAppleEndpoints()
        let fastTargets = (try? await fastTargetsTask) ?? []
        let appleEndpoints = try? await appleEndpointsTask
        try Task.checkCancellation()

        let validFastTargets = fastTargets.filter { rangeURL(for: $0, byteCount: downloadRangeBytes) != nil }
        let fastDownloadURLs = validFastTargets.compactMap { rangeURL(for: $0, byteCount: downloadRangeBytes) }
        let useFastEndpoints = !validFastTargets.isEmpty
        let latencyURL: URL?
        let downloadURLs: [URL]
        let uploadURLs: [URL]

        if useFastEndpoints {
            latencyURL = validFastTargets.first.flatMap { pingURL(for: $0) }
            downloadURLs = parallelStreams(from: fastDownloadURLs)
            uploadURLs = parallelStreams(from: validFastTargets)
        } else if let appleEndpoints {
            latencyURL = pingURL(for: appleEndpoints.smallDownload)
            downloadURLs = parallelStreams(from: Array(repeating: appleEndpoints.largeDownload, count: streamCount))
            uploadURLs = parallelStreams(from: Array(repeating: appleEndpoints.upload, count: streamCount))
        } else {
            throw SpeedTestFailure.serversUnavailable
        }

        guard let latencyURL, !downloadURLs.isEmpty, !uploadURLs.isEmpty else {
            throw SpeedTestFailure.serversUnavailable
        }

        let latency = try await measureLatency(url: latencyURL, onProgress: onProgress)
        try Task.checkCancellation()
        await onProgress(.init(
            phase: .ping,
            fraction: 1,
            detail: "Latency measured",
            pingMs: latency.pingMs,
            jitterMs: latency.jitterMs
        ))

        let downloadMbps = try await measureTransfer(
            urls: downloadURLs,
            direction: .download,
            phase: .download,
            payload: nil,
            onProgress: onProgress
        )
        try requireSpeedTestNetwork()
        await onProgress(.init(
            phase: .download,
            fraction: 1,
            detail: "Testing download · 100%",
            currentMbps: downloadMbps,
            pingMs: latency.pingMs,
            jitterMs: latency.jitterMs,
            elapsed: transferWindow,
            testDownMbps: downloadMbps
        ))

        let uploadPayload = randomPayload(count: uploadPayloadBytes)
        let uploadMbps = try await measureTransfer(
            urls: uploadURLs,
            direction: .upload,
            phase: .upload,
            payload: uploadPayload,
            onProgress: onProgress
        )
        try requireSpeedTestNetwork()
        await onProgress(.init(
            phase: .upload,
            fraction: 1,
            detail: "Testing upload · 100%",
            currentMbps: uploadMbps,
            pingMs: latency.pingMs,
            jitterMs: latency.jitterMs,
            elapsed: transferWindow,
            testUpMbps: uploadMbps
        ))

        guard latency.pingMs.isFinite, latency.jitterMs.isFinite,
              downloadMbps.isFinite, uploadMbps.isFinite,
              latency.pingMs > 0, latency.jitterMs > 0,
              downloadMbps > 0, uploadMbps > 0 else {
            throw SpeedTestFailure.serversUnavailable
        }

        return SpeedTestResult(
            pingMs: latency.pingMs,
            jitterMs: latency.jitterMs,
            downloadMbps: downloadMbps,
            uploadMbps: uploadMbps
        )
    }

    private static func fetchFastTargets() async throws -> [URL] {
        try requireSpeedTestNetwork()
        var request = URLRequest(url: discoveryURL)
        request.timeoutInterval = 8
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let configuration = URLSessionConfiguration.ephemeral
        configuration.allowsCellularAccess = false
        configuration.waitsForConnectivity = false
        configuration.urlCache = nil
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let (data, response) = try await session.data(for: request)

        guard let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode),
              let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let targets = object["targets"] as? [[String: Any]] else {
            throw SpeedTestFailure.serversUnavailable
        }
        return Array(targets.prefix(5).compactMap { item in
            guard let value = item["url"] as? String,
                  let url = URL(string: value),
                  url.scheme?.lowercased() == "https",
                  let host = url.host?.lowercased(),
                  host != "api.fast.com",
                  !host.hasSuffix(".api.fast.com") else { return nil }
            return url
        })
    }

    private static func fetchAppleEndpoints() async throws -> AppleEndpoints {
        try requireSpeedTestNetwork()
        var request = URLRequest(url: appleConfigURL)
        request.timeoutInterval = 8
        request.cachePolicy = .reloadIgnoringLocalCacheData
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

    private static func measureLatency(
        url: URL,
        onProgress: @escaping @Sendable (SpeedTestProgress) async -> Void
    ) async throws -> (pingMs: Double, jitterMs: Double) {
        let probeSession = LatencyProbeSession()
        defer { probeSession.finish() }

        var samples: [LatencyProbeSample] = []
        for index in 0..<probeCount {
            try Task.checkCancellation()
            try requireSpeedTestNetwork()
            do {
                samples.append(try await probeSession.probe(url))
            } catch {
                if Task.isCancelled {
                    throw CancellationError()
                }
                throw SpeedTestFailure.latencyFailed
            }

            let warmSamples = Array(samples.dropFirst(probeWarmupCount))
            let runningStats = Self.latencyStats(from: warmSamples)
            await onProgress(.init(
                phase: .ping,
                fraction: Double(index + 1) / Double(probeCount),
                detail: "Probing latency · \(index + 1)/\(probeCount)",
                pingMs: runningStats?.pingMs,
                jitterMs: runningStats?.jitterMs
            ))
            if index < probeCount - 1 {
                try await Task.sleep(nanoseconds: probeSpacingNanoseconds)
            }
        }

        let warmSamples = Array(samples.dropFirst(probeWarmupCount))
        guard let stats = Self.latencyStats(from: warmSamples),
              let jitterMs = stats.jitterMs else {
            throw SpeedTestFailure.latencyFailed
        }
        return (stats.pingMs, jitterMs)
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

    private static func measureTransfer(
        urls: [URL],
        direction: TransferDirection,
        phase: SpeedTestPhase,
        payload: Data?,
        onProgress: @escaping @Sendable (SpeedTestProgress) async -> Void
    ) async throws -> Double {
        guard urls.count == streamCount,
              direction == .download ? payload == nil : payload != nil else {
            throw phase == .download ? SpeedTestFailure.downloadFailed : SpeedTestFailure.uploadFailed
        }

        let session = HTTPTransferSession()
        let totalBytes = TransferByteCounter()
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
            session.cancelAll()
            session.finish()
        }

        let outcomes = await withTaskCancellationHandler {
            await withTaskGroup(of: TransferWorkerResult.self) { group in
                for url in urls {
                    let streamBytes = TransferByteCounter()
                    group.addTask {
                        var failed = false
                        while Date() < deadline && !Task.isCancelled {
                            guard NetworkMonitor.shared.speedTestAllowed else {
                                failed = true
                                break
                            }
                            do {
                                let transferred: Int64
                                switch direction {
                                case .download:
                                    transferred = try await session.download(url, counters: [totalBytes, streamBytes])
                                case .upload:
                                    guard let payload else {
                                        return TransferWorkerResult(bytes: streamBytes.total, failed: true)
                                    }
                                    transferred = try await session.upload(url, body: payload, counters: [totalBytes, streamBytes])
                                }
                                if transferred <= 0 {
                                    failed = true
                                    break
                                }
                            } catch {
                                if Task.isCancelled || Date() >= deadline || (error as? URLError)?.code == .cancelled {
                                    break
                                }
                                failed = true
                                break
                            }
                        }
                        return TransferWorkerResult(bytes: streamBytes.total, failed: failed)
                    }
                }

                await onProgress(.init(
                    phase: phase,
                    fraction: 0,
                    detail: phase == .download ? "Testing download · 0%" : "Testing upload · 0%",
                    elapsed: 0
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
                        group.cancelAll()
                        session.cancelAll()
                        var results: [TransferWorkerResult] = []
                        for await result in group { results.append(result) }
                        return results
                    }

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
                    await onProgress(.init(
                        phase: phase,
                        fraction: fraction,
                        detail: detail,
                        currentMbps: liveMbps,
                        elapsed: elapsed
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

                group.cancelAll()
                session.cancelAll()
                var results: [TransferWorkerResult] = []
                for await result in group { results.append(result) }
                return results
            }
        } onCancel: {
            session.cancelAll()
        }

        try Task.checkCancellation()
        try requireSpeedTestNetwork()
        let expectedDirectionFailure = phase == .download
            ? SpeedTestFailure.downloadFailed
            : SpeedTestFailure.uploadFailed
        guard totalBytes.total > 0,
              outcomes.count == streamCount,
              outcomes.allSatisfy({ !$0.failed && $0.bytes > 0 }),
              samples.count == sliceCount else {
            throw expectedDirectionFailure
        }

        guard let result = Self.trimmedMean(of: samples) else { throw expectedDirectionFailure }
        guard result.isFinite, result > 0 else { throw expectedDirectionFailure }
        return result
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

    private static func trimmedMean(of samples: [Double]) -> Double? {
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
