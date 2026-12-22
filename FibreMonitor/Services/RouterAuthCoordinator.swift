import Foundation

/// Shares one login attempt for every request using the same Huawei client and cookie store.
public actor RouterAuthCoordinator {
    private let transport: OntTransport
    private var credentials: HuaweiOntClient.Credentials
    private var loginTask: Task<Void, Error>?
    private var isAuthenticated = false
    private var credentialsPreviouslyValidated = false
    private var authFailure: RouterAuthFailure?
    private var detectedIdentity: HuaweiOntClient.RouterIdentity?
    private var isUpdatingCredentials = false
    private var sessionGeneration: UInt64 = 0
    private var sessionResetID: UUID?
    private var sessionResetTask: Task<Void, Never>?

    public init(
        credentials: HuaweiOntClient.Credentials,
        transport: OntTransport,
        credentialsPreviouslyValidated: Bool = false
    ) {
        self.credentials = credentials
        self.transport = transport
        self.credentialsPreviouslyValidated = credentialsPreviouslyValidated
    }

    public func authenticate() async throws -> HuaweiOntClient.RouterIdentity? {
        await waitForSessionReset()
        guard !isUpdatingCredentials else { throw CancellationError() }
        try await transport.validateRouterNetwork()

        if case .invalidCredentials? = authFailure {
            throw OntError.loginRejected
        }
        if case .loginNotRecognized? = authFailure {
            throw OntError.loginNotRecognized
        }
        if case .temporarilyLocked(let retryAt)? = authFailure {
            if Date() < retryAt { throw OntError.loginTemporarilyLocked }
            authFailure = nil
        }
        if isAuthenticated { return detectedIdentity }

        if let loginTask {
            try await loginTask.value
            return detectedIdentity
        }

        let loginCredentials = credentials
        let startGeneration = sessionGeneration
        let task = Task<Void, Error> {
            try await self.performLogin(using: loginCredentials)
            try self.completeLogin(startedIn: startGeneration)
        }
        loginTask = task
        do {
            try await task.value
            return detectedIdentity
        } catch {
            // A finished attempt left here would make later requests skip logging in.
            if loginTask == task { loginTask = nil }
            if sessionGeneration == startGeneration {
                if !isUpdatingCredentials, let ontError = error as? OntError {
                    switch ontError {
                    case .loginTemporarilyLocked:
                        authFailure = .temporarilyLocked(retryAt: Date().addingTimeInterval(65))
                    case .loginRejected:
                        authFailure = credentialsPreviouslyValidated
                            ? .temporarilyLocked(retryAt: Date().addingTimeInterval(5))
                            : .invalidCredentials
                    case .loginNotRecognized:
                        authFailure = credentialsPreviouslyValidated
                            ? .temporarilyLocked(retryAt: Date().addingTimeInterval(5))
                            : .loginNotRecognized
                    default:
                        break
                    }
                }
            }
            throw error
        }
    }

    /// Runs as the last step of the login task, so every request waiting for it resumes in the new session.
    private func completeLogin(startedIn startGeneration: UInt64) throws {
        guard !isUpdatingCredentials, sessionGeneration == startGeneration else {
            throw CancellationError()
        }
        loginTask = nil
        isAuthenticated = true
        credentialsPreviouslyValidated = true
        sessionGeneration &+= 1
        authFailure = nil
    }

    public func currentFailure() -> RouterAuthFailure? {
        if case .temporarilyLocked(let retryAt)? = authFailure, Date() >= retryAt {
            return nil
        }
        return authFailure
    }

    public func currentGeneration() -> UInt64 { sessionGeneration }

    public func invalidateSession() async {
        markSessionInvalid()
        await resetRouterCookies()
    }

    private func markSessionInvalid() {
        isAuthenticated = false
        detectedIdentity = nil
        authFailure = nil
        sessionGeneration &+= 1
    }

    private func resetRouterCookies() async {
        let resetID = UUID()
        let host = credentials.host
        let resetTask = Task { await transport.resetSession(host: host) }
        sessionResetID = resetID
        sessionResetTask = resetTask
        await resetTask.value
        if sessionResetID == resetID {
            sessionResetID = nil
            sessionResetTask = nil
        }
    }

    private func waitForSessionReset() async {
        guard let resetID = sessionResetID, let resetTask = sessionResetTask else { return }
        await resetTask.value
        if sessionResetID == resetID {
            sessionResetID = nil
            sessionResetTask = nil
        }
    }

    public func beginSessionClose() async {
        isUpdatingCredentials = true
        if let loginTask {
            loginTask.cancel()
            _ = try? await loginTask.value
        }
        loginTask = nil
        markSessionInvalid()
    }

    /// Cancels a pending login and forgets the live session when the phone leaves Wi-Fi.
    /// Credential and lockout state are preserved so a real authentication problem is not hidden.
    public func suspendForNetworkLoss() async {
        if let loginTask {
            loginTask.cancel()
            _ = try? await loginTask.value
        }
        loginTask = nil
        isAuthenticated = false
        detectedIdentity = nil
        sessionGeneration &+= 1
        await resetRouterCookies()
    }

    public func finishSessionClose() {
        isUpdatingCredentials = false
    }

    /// Ends the session a request failed in. While a login is still running there is no session to end, and a
    /// late failure from the previous one must not cancel that login.
    @discardableResult
    public func invalidateSession(ifGeneration generation: UInt64) async -> Bool {
        guard isAuthenticated, sessionGeneration == generation else { return false }
        markSessionInvalid()
        await resetRouterCookies()
        return true
    }

    public func clearInvalidCredentialsForRetry() async {
        guard authFailure != nil else { return }
        authFailure = nil
        isAuthenticated = false
        detectedIdentity = nil
        sessionGeneration &+= 1
        await resetRouterCookies()
    }

    public func updateCredentials(_ newCredentials: HuaweiOntClient.Credentials) async {
        isUpdatingCredentials = true
        if let loginTask {
            loginTask.cancel()
            _ = try? await loginTask.value
        }
        loginTask = nil
        let credentialsChanged = newCredentials != credentials
        credentials = newCredentials
        isAuthenticated = false
        if credentialsChanged {
            credentialsPreviouslyValidated = false
        }
        sessionGeneration &+= 1
        authFailure = nil
        detectedIdentity = nil
        isUpdatingCredentials = false
    }

    private func performLogin(using credentials: HuaweiOntClient.Credentials) async throws {
        try await transport.validateRouterNetwork()
        await transport.resetSession(host: credentials.host)

        // Token and login requests are deliberately sequential and use this transport's
        // single URLSession cookie store.
        let token = HuaweiJs.clean(try await sendLogin(.init(.post, "/asp/GetRandCount.asp"), host: credentials.host))
        guard !token.isEmpty, !token.contains("<") else {
            // Some firmware returns an empty or HTML body while its login service is busy.
            throw OntError.loginTemporarilyLocked
        }

        let reply = try await sendLogin(.init(.post, "/login.cgi", form: [
            ("UserName", credentials.username),
            ("PassWord", Data(credentials.password.utf8).base64EncodedString()),
            ("Language", "english"),
            ("x.X_HW_Token", token),
        ], ajax: false), host: credentials.host)

        guard reply.contains("index.asp") else {
            detectedIdentity = try await identityAfterUnfamiliarReply(reply, host: credentials.host)
            return
        }

        if let indexText = try? await transport.send(
            .init(.get, "/index.asp", ajax: false),
            host: credentials.host
        ), let identity = Self.identity(in: indexText) {
            detectedIdentity = identity
        }
    }

    /// Sends a login request. A router without that page has a different login, which isn't a wrong password.
    private func sendLogin(_ request: OntRequest, host: String) async throws -> String {
        do {
            return try await transport.send(request, host: host)
        } catch OntError.pageUnavailable(_) {
            throw OntError.loginNotRecognized
        }
    }

    /// The usual reply to a correct password names `index.asp`. For any other reply, the main page shows
    /// whether a session was opened anyway; without that proof this throws what most likely went wrong.
    private func identityAfterUnfamiliarReply(_ reply: String, host: String) async throws -> HuaweiOntClient.RouterIdentity {
        if Self.looksLikeTemporaryLockout(reply) { throw OntError.loginTemporarilyLocked }
        if HuaweiOntClient.looksLikeLoginPage(reply) { throw OntError.loginRejected }

        let index: String
        do {
            index = try await transport.send(.init(.get, "/index.asp", ajax: false), host: host)
        } catch let error as URLError where error.code != .badServerResponse && error.code != .fileDoesNotExist {
            throw error
        } catch {
            index = ""
        }
        if !HuaweiOntClient.looksLikeLoginPage(index), let identity = Self.identity(in: index) {
            // Only a real session gets a token. Without this check, a public main page would look like a login
            // and every later request would try the password again.
            let token = (try? await transport.send(.init(.post, "/html/ssmp/common/GetRandToken.asp"), host: host))
                .map(HuaweiJs.clean) ?? ""
            if !token.isEmpty, !token.contains("<") { return identity }
        }

        // Sending the browser back to the start page is how a wrong password usually ends.
        let target = HuaweiJs.stringVar("pageName", in: reply)?.lowercased()
        let returnsToLogin = target == "/" || target?.contains("login") == true
        throw returnsToLogin || HuaweiOntClient.looksLikeLoginPage(index)
            ? OntError.loginRejected
            : OntError.loginNotRecognized
    }

    private static func identity(in page: String) -> HuaweiOntClient.RouterIdentity? {
        func value(_ name: String) -> String? {
            let text = HuaweiJs.stringVar(name, in: page)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return text.isEmpty ? nil : text
        }
        let identity = HuaweiOntClient.RouterIdentity(model: value("ProductName"), cfgMode: value("CfgMode"))
        return identity.model == nil && identity.cfgMode == nil ? nil : identity
    }

    private static func looksLikeTemporaryLockout(_ response: String) -> Bool {
        let text = response.lowercased()
        let indicators = [
            "temporarily locked", "login locked", "account locked", "locked out", "lockout",
            "too many attempts", "too many failed", "login attempts exceeded", "try again later",
            "retry after", "attempt limit", "session busy", "router busy", "please wait",
            "login in progress", "already logged in",
            "another session", "user already", "账号锁定", "登录锁定", "尝试次数过多",
        ]
        return indicators.contains { text.contains($0) }
    }
}
