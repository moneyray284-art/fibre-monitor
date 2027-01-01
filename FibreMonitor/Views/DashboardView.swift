import SwiftUI

public struct DashboardView: View {
    @ObservedObject var viewModel: MonitorViewModel
    @ObservedObject var speedTestCoordinator: SpeedTestCoordinator
    @ObservedObject var settings: SettingsStore
    @State private var showSettings = false
    @State private var showConnectionDiagnosis = false
    @State private var viewportWidth: CGFloat = 0
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    private var usesTwoColumnLayout: Bool {
        horizontalSizeClass == .regular && (viewportWidth == 0 ? LinkWaveDevice.isPad : viewportWidth >= 720)
    }

    public init(viewModel: MonitorViewModel, speedTestCoordinator: SpeedTestCoordinator) {
        self.viewModel = viewModel
        self.speedTestCoordinator = speedTestCoordinator
        self.settings = viewModel.settings
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: usesTwoColumnLayout ? 16 : 14) {
                    if !settings.isConfigured {
                        NoRouterCard {
                            showSettings = true
                        }
                        .frame(maxWidth: horizontalSizeClass == .regular ? 540 : .infinity)
                    } else {
                        if usesTwoColumnLayout {
                            statusBanners

                            HStack(alignment: .top, spacing: 16) {
                                VStack(spacing: 16) {
                                    routerHeaderCard
                                    connectionCheckCard
                                }
                                .frame(maxWidth: .infinity, alignment: .top)

                                VStack(spacing: 16) {
                                    homeSummaryRow
                                    homeSpeedTestSummaryCard
                                }
                                .frame(maxWidth: .infinity, alignment: .top)
                            }
                        } else {
                            routerHeaderCard
                            statusBanners
                            homeSummaryRow
                            homeSpeedTestSummaryCard
                            connectionCheckCard
                        }
                    }
                }
                .linkWaveAdaptiveContainer(maxWidth: 1040)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .linkWaveTrackWidth($viewportWidth)
            .background { LiquidGlassBackground() }
            .liquidGlassScrollEdges()
            .alwaysScrollBounce()
            .refreshable { await viewModel.refreshAll(forceReauthIfNeeded: true) }
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                StandaloneTopBarLeadingItem(content: AnyView(
                    ProfileAvatarPickerButton(viewModel: viewModel)
                        .frame(width: 44, height: 44)
                ))
                ToolbarItem(placement: .principal) {
                    LinkWaveWordmark(
                        nodesArePulsing: false,
                        white: settings.themePalette(for: colorScheme).textPrimary.color,
                        cyan: settings.logoColor.color(for: colorScheme),
                        fontSize: 18
                    )
                }
                StandaloneTopBarTrailingItem(
                    content: AnyView(homeToolbarButton(
                        symbol: "arrow.clockwise",
                        label: "Refresh router data",
                        isDisabled: viewModel.isRefreshing || !settings.isConfigured,
                        isRefreshing: viewModel.isRefreshing
                    ) {
                        Task { await viewModel.refreshAll(forceReauthIfNeeded: true) }
                    })
                )
                StandaloneTopBarTrailingItem(
                    content: AnyView(homeToolbarButton(symbol: "gearshape", label: "Settings") {
                        showSettings = true
                    })
                )
            }
            .navigationDestination(isPresented: $showSettings) {
                SettingsTabView(viewModel: viewModel)
                    .toolbar(.hidden, for: .tabBar)
            }
            .sheet(isPresented: $showConnectionDiagnosis) {
                DiagnoseConnectionSheet(diagnosis: connectionDiagnosis, perform: performDiagnosisAction)
                    .presentationDetents([.medium, .large])
            }
            .onChange(of: showSettings) { isPresented in
                if !isPresented { viewModel.settingsDidDismiss() }
            }
        }
    }

    private var routerHeaderCard: some View {
        RouterHeaderCard(
            viewModel: viewModel,
            settings: settings,
            testDownloadMbps: speedTestCoordinator.liveDownloadMbps,
            testUploadMbps: speedTestCoordinator.liveUploadMbps,
            testPhase: speedTestCoordinator.phase == .idle ? nil : speedTestCoordinator.phase
        )
    }

    @ViewBuilder
    private var statusBanners: some View {
        if !viewModel.isConnectedToWiFi {
            NetworkStatusBanner(
                message: "Not connected to Wi-Fi — turn on Wi-Fi to connect to your router",
                symbol: "wifi.slash"
            )
        } else if !viewModel.hasInternetPath {
            NetworkStatusBanner(
                message: "Wi-Fi is connected, but no internet path is available",
                symbol: "network"
            )
        }

        if viewModel.isTrafficUnavailable, viewModel.isConnected {
            NetworkStatusBanner(
                message: "Connected, but this router isn't sharing its live speed and data usage",
                symbol: "speedometer"
            )
        }

        if let err = viewModel.errorMessage, !viewModel.isLoggedOut, viewModel.isConnectedToWiFi {
            ErrorBanner(
                message: err,
                suggestFallback: viewModel.shouldSuggestFallbackHost,
                onTryFallback: { Task { await viewModel.useFallbackHost() } },
                openSettings: { showSettings = true }
            )
        }
    }

    private var homeSummaryRow: some View {
        HomeSummaryRow(
            summary: settings.dataUsageSummary,
            onlineCount: viewModel.homeOnlineDeviceCount,
            offlineCount: viewModel.homeOfflineDeviceCount,
            openUsage: { viewModel.selectedTab = .usage },
            openClients: { viewModel.selectedTab = .clients }
        )
    }

    private var homeSpeedTestSummaryCard: some View {
        HomeSpeedTestSummaryCard(
            viewModel: viewModel,
            coordinator: speedTestCoordinator,
            openSpeedTab: { viewModel.selectedTab = .speed },
            quickRunTest: {
                viewModel.selectedTab = .speed
                if !speedTestCoordinator.isRunning {
                    speedTestCoordinator.startSpeedTest()
                }
            }
        )
    }

    private var connectionCheckCard: some View {
        ConnectionCheckCard(
            diagnosis: connectionDiagnosis,
            openDiagnosis: { showConnectionDiagnosis = true }
        )
    }

    private var connectionDiagnosis: ConnectionDiagnosis {
        let summary = settings.dataUsageSummary
        let todaySum = summary.todayDownloadBytes.addingReportingOverflow(summary.todayUploadBytes)
        let snapshot = RouterSnapshot(
            routerProfileID: settings.activeProfile?.id.uuidString,
            routerHost: settings.activeProfile?.host,
            routerModel: viewModel.displayModelName,
            rxPowerDbm: viewModel.optical.rxPowerDbm,
            todayDownloadBytes: summary.todayDownloadBytes,
            todayUploadBytes: summary.todayUploadBytes,
            todayTotalBytes: todaySum.overflow ? UInt64.max : todaySum.partialValue,
            onlineClientCount: viewModel.homeOnlineDeviceCount,
            offlineClientCount: viewModel.homeOfflineDeviceCount,
            pppoeUptimeSeconds: viewModel.wan.uptimeSeconds > 0 ? viewModel.wan.uptimeSeconds : nil,
            updatedAt: viewModel.lastUpdate ?? Date()
        )
        return NetworkInsightsAnalyzer.diagnose(
            snapshot: snapshot,
            devices: viewModel.devices,
            blockedDevices: viewModel.blockedDevices,
            wifi: viewModel.wifi,
            speedTest: viewModel.activeSpeedTestRecord?.result
        )
    }

    private func performDiagnosisAction(_ action: ConnectionDiagnosisAction) {
        showConnectionDiagnosis = false
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 280_000_000)
            switch action {
            case .reviewWiFiBands:
                viewModel.selectedTab = .wifi
            case .runSpeedTest:
                viewModel.selectedTab = .speed
                if !speedTestCoordinator.isRunning {
                    speedTestCoordinator.startSpeedTest()
                }
            }
        }
    }

    private func homeToolbarButton(
        symbol: String,
        label: String,
        isDisabled: Bool = false,
        isRefreshing: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Group {
                if isRefreshing {
                    ProgressView().controlSize(.mini)
                } else {
                    Image(systemName: symbol)
                        .font(.system(size: 15, weight: .semibold))
                }
            }
            .frame(width: 38, height: 38)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .modifier(LiquidGlassToolbarCircleModifier())
        .frame(width: 44, height: 44)
        .accessibilityLabel(label)
        .disabled(isDisabled)
    }
}

private struct RouterHeaderCard: View {
    @ObservedObject var viewModel: MonitorViewModel
    @ObservedObject var settings: SettingsStore
    let testDownloadMbps: Double?
    let testUploadMbps: Double?
    let testPhase: SpeedTestPhase?
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.linkWaveSurfaceStyle) private var surfaceStyle

    private var activePalette: ThemePalette { settings.themePalette(for: colorScheme) }
    private var activeAccent: Color { activePalette.textAccent }
    private var surfaceBase: Color { activePalette.backgroundPrimary }
    private var heroPrimary: Color { activePalette.textPrimary.color }
    private var heroSecondary: Color { activePalette.textSecondary.color }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            heroHeader
            CompactSpeedCard(
                traffic: viewModel.traffic,
                downloadOverrideMbps: testDownloadMbps,
                uploadOverrideMbps: testUploadMbps,
                activePhase: testPhase,
                isTestRunning: viewModel.isSpeedTestRunning,
                accent: activeAccent,
                primary: heroPrimary,
                secondary: heroSecondary,
                isDark: colorScheme == .dark
            )
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(
                activePalette.backgroundSecondary.opacity(colorScheme == .dark ? 0.28 : 0.48),
                in: RoundedRectangle(cornerRadius: 18, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(heroPrimary.opacity(colorScheme == .dark ? 0.08 : 0.07), lineWidth: 0.8)
            }
            Rectangle()
                .fill(heroPrimary.opacity(0.13))
                .frame(height: 0.5)
            HStack(spacing: 6) {
                Image(systemName: "clock")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(activeAccent)
                Text("Last updated: \(viewModel.lastUpdate?.formatted(date: .omitted, time: .shortened) ?? "—")")
                    .font(.caption2)
                    .monospacedDigit()
                    .foregroundStyle(heroSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 4)
                if viewModel.isLoggedOut {
                    Button("Reconnect") {
                        viewModel.reconnectSession()
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(activeAccent)
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(16)
        .background {
            gatewaySurface
        }
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(gatewayBorder, lineWidth: 1)
        }
        .overlay(alignment: .top) {
            if surfaceStyle != .cleanSolid {
                Rectangle()
                    .fill(Color.white.opacity(colorScheme == .light
                        ? (surfaceStyle == .frosted ? 0.14 : 0.28)
                        : (surfaceStyle == .frosted ? 0.11 : 0.22)))
                    .frame(height: 1)
                    .padding(.horizontal, 22)
                    .padding(.top, 1)
                    .allowsHitTesting(false)
            }
        }
        .overlay(alignment: .bottom) {
            if surfaceStyle == .liquidGlass {
                Rectangle()
                    .fill(Color.white.opacity(colorScheme == .light ? 0.08 : 0.06))
                    .frame(height: 1)
                    .padding(.horizontal, 22)
                    .padding(.bottom, 1)
                    .allowsHitTesting(false)
            }
        }
        .shadow(
            color: Color.black.opacity(surfaceStyle == .liquidGlass ? 0.28 : 0.18),
            radius: surfaceStyle == .liquidGlass ? 18 : 10,
            y: surfaceStyle == .liquidGlass ? 8 : 5
        )
        .animation(.easeInOut(duration: 0.18), value: surfaceStyle)
        .animation(.easeInOut(duration: 0.18), value: colorScheme)
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var gatewaySurface: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        switch surfaceStyle {
        case .cleanSolid:
            ZStack {
                shape.fill(surfaceBase.opacity(0.92))
                shape.fill(
                    LinearGradient(
                        colors: [
                            activeAccent.opacity(colorScheme == .dark ? 0.10 : 0.07),
                            activeAccent.opacity(0.02),
                            .clear
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            }
        case .frosted:
            ZStack {
                shape.fill(.ultraThinMaterial)
                shape.fill(surfaceBase.opacity(colorScheme == .light ? 0.80 : 0.74))
                shape.fill(
                    RadialGradient(
                        colors: [
                            activeAccent.opacity(colorScheme == .dark ? 0.13 : 0.09),
                            .clear
                        ],
                        center: .topLeading,
                        startRadius: 4,
                        endRadius: 180
                    )
                )
            }
        case .liquidGlass:
            ZStack {
                shape.fill(.regularMaterial)
                shape.fill(surfaceBase.opacity(colorScheme == .light ? 0.72 : 0.60))
                shape.fill(
                    RadialGradient(
                        colors: [
                            activeAccent.opacity(colorScheme == .dark ? 0.16 : 0.12),
                            activeAccent.opacity(0.02),
                            .clear
                        ],
                        center: .topLeading,
                        startRadius: 8,
                        endRadius: 210
                    )
                )
                shape.fill(LinearGradient(
                    stops: colorScheme == .light
                        ? [
                            .init(color: .white.opacity(0.15), location: 0),
                            .init(color: .white.opacity(0.03), location: 0.5),
                            .init(color: .white.opacity(0.07), location: 1)
                        ]
                        : [
                            .init(color: .white.opacity(0.12), location: 0),
                            .init(color: .white.opacity(0.02), location: 0.5),
                            .init(color: .white.opacity(0.06), location: 1)
                        ],
                    startPoint: .top,
                    endPoint: .bottom
                ))
            }
        }
    }

    private var gatewayBorder: AnyShapeStyle {
        switch surfaceStyle {
        case .cleanSolid:
            AnyShapeStyle(LinearGradient(
                colors: [
                    activeAccent.opacity(0.18),
                    (colorScheme == .dark ? Color.white : Color.black).opacity(0.10)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ))
        case .frosted:
            AnyShapeStyle(colorScheme == .dark
                ? Color.white.opacity(0.12)
                : activeAccent.opacity(0.20))
        case .liquidGlass:
            AnyShapeStyle(colorScheme == .dark
                ? Color.white.opacity(0.18)
                : activeAccent.opacity(0.24))
        }
    }

    private var heroHeader: some View {
        HStack(spacing: 10) {
            HuaweiOptiXstarIllustration(
                isOnline: viewModel.isConnected,
                wifiOnline: wifiOnline,
                accent: activeAccent,
                chassisTop: activePalette.backgroundElevated,
                chassisBottom: activePalette.backgroundTertiary,
                foreground: heroPrimary,
                isDark: colorScheme == .dark
            )
            .frame(width: 78, height: 78)
            .background(
                activeAccent.opacity(colorScheme == .dark ? 0.07 : 0.055),
                in: RoundedRectangle(cornerRadius: 18, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(activeAccent.opacity(colorScheme == .dark ? 0.16 : 0.12), lineWidth: 0.8)
            }
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 6) {
                Text("HOME NETWORK")
                    .font(.system(size: 8, weight: .bold, design: .rounded))
                    .foregroundStyle(heroSecondary)
                    .tracking(1.1)

                HStack(spacing: 5) {
                    Circle()
                        .fill(statusColor)
                        .overlay {
                            Circle()
                                .stroke(statusColor.opacity(0.55), lineWidth: 2)
                                .scaleEffect(viewModel.connectionState == .connected ? 1.45 : 1)
                        }
                        .frame(width: 6, height: 6)
                    Text(statusText)
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .foregroundStyle(statusColor)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(statusColor.opacity(0.13), in: Capsule())
                .overlay(Capsule().stroke(statusColor.opacity(0.28), lineWidth: 0.7))

                Text(settings.activeProfile?.routerDisplayName ?? "Fibre Router")
                    .font(.system(.subheadline, design: .rounded).weight(.bold))
                    .foregroundStyle(heroPrimary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.82)
                Text(viewModel.displayModelName)
                    .font(.caption2.monospaced())
                    .foregroundStyle(heroSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            FibreSignalMeter(
                rxPowerDbm: viewModel.optical.rxPowerDbm,
                accent: activeAccent,
                primary: heroPrimary,
                secondary: heroSecondary
            )
        }
    }

    private var statusColor: Color {
        if !viewModel.isConnectedToWiFi { return .red }
        if !viewModel.hasInternetPath { return .orange }
        if viewModel.isLoggedOut { return heroSecondary }
        switch viewModel.connectionState {
        case .connected: return .green
        case .connecting, .temporarilyLocked: return .orange
        case .invalidCredentials, .offline: return .red
        }
    }

    private var statusText: String {
        if !viewModel.isConnectedToWiFi { return "No Wi-Fi" }
        if !viewModel.hasInternetPath { return "No internet" }
        if viewModel.isLoggedOut { return "Reconnect" }
        switch viewModel.connectionState {
        case .connected:
            return "Connected"
        case .connecting:
            return "Connecting"
        case .temporarilyLocked:
            return "Login paused"
        case .invalidCredentials:
            return "Login failed"
        case .offline:
            return "Offline"
        }
    }

    private var wifiOnline: Bool {
        let reportedStates = viewModel.wifi.radios.map(\.enabled) + viewModel.wifi.networks.map(\.enabled)
        return reportedStates.isEmpty ? viewModel.isConnected : reportedStates.contains(true)
    }
}

private struct ConnectionCheckCard: View {
    let diagnosis: ConnectionDiagnosis
    let openDiagnosis: () -> Void
    @Environment(\.linkWaveThemePalette) private var palette

    var body: some View {
        Button(action: openDiagnosis) {
            HStack(spacing: 10) {
                Image(systemName: "dot.radiowaves.left.and.right")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(statusColor)
                    .frame(width: 36, height: 36)
                    .background(statusColor.opacity(0.13), in: Circle())
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 3) {
                    Text("Connection Check · \(diagnosis.severity.label)")
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(2)
                    Text(diagnosis.inlineHint)
                        .font(.caption.monospacedDigit())
                        .linkWaveText(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                HStack(spacing: 4) {
                    Text("Diagnose")
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.bold))
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(palette.textAccent)
                .fixedSize()
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(palette.backgroundTertiary.opacity(0.72), in: Capsule())
            }
            .contentShape(Rectangle())
            .padding(2)
            .background(statusColor.opacity(0.07), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .linkWaveGlassCard(padding: 14)
        .accessibilityLabel("Connection Check, \(diagnosis.severity.label). \(diagnosis.inlineHint). Diagnose.")
    }

    private var statusColor: Color {
        switch diagnosis.severity {
        case .optimal: .green
        case .pending: palette.textSecondary.color
        case .warning: .orange
        case .critical: .pink
        }
    }
}

private struct NetworkStatusBanner: View {
    let message: String
    let symbol: String

    var body: some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: symbol)
                .foregroundStyle(.orange)
            Text(message)
                .font(.caption)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .linkWaveGlassCard(padding: 12)
        .accessibilityElement(children: .combine)
    }
}

private struct HuaweiOptiXstarIllustration: View {
    let isOnline: Bool
    let wifiOnline: Bool
    let accent: Color
    let chassisTop: Color
    let chassisBottom: Color
    let foreground: Color
    let isDark: Bool

    private var ponLight: Color { isOnline ? .green : .red }
    private var wlanLight: Color { isOnline && wifiOnline ? accent : .orange }

    var body: some View {
        ZStack {
            Capsule()
                .fill(accent.opacity(0.78))
                .frame(width: 2, height: 22)
                .rotationEffect(.degrees(-12))
                .offset(x: -20, y: -16)
            Capsule()
                .fill(accent.opacity(0.78))
                .frame(width: 2, height: 22)
                .rotationEffect(.degrees(12))
                .offset(x: 20, y: -16)

            Image(systemName: "wifi")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(accent.opacity(0.8))
                .offset(y: -24)

            RouterChassis()
                .fill(LinearGradient(
                    colors: [chassisTop, chassisBottom],
                    startPoint: .top,
                    endPoint: .bottom
                ))
                .frame(width: 58, height: 22)
                .overlay {
                    RouterChassis().stroke(accent.opacity(isDark ? 0.48 : 0.34), lineWidth: 0.8)
                }
                .overlay(alignment: .bottomLeading) {
                    HStack(spacing: 5) {
                        Circle().fill(ponLight).frame(width: 4, height: 4)
                        Circle().fill(wlanLight).frame(width: 4, height: 4)
                    }
                    .padding(.leading, 9)
                    .padding(.bottom, 5)
                }
                .overlay(alignment: .topTrailing) {
                    VStack(alignment: .trailing, spacing: 2) {
                        ForEach(0..<3, id: \.self) { _ in
                            Capsule().fill(foreground.opacity(isDark ? 0.22 : 0.18)).frame(width: 11, height: 1)
                        }
                    }
                    .padding(.top, 8)
                    .padding(.trailing, 7)
                }
                .overlay {
                    Rectangle()
                        .fill(foreground.opacity(isDark ? 0.12 : 0.08))
                        .frame(height: 1)
                        .padding(.horizontal, 8)
                        .offset(y: 1)
                }
        }
        .frame(width: 70, height: 70)
        .accessibilityLabel("Huawei OptiXstar HG8145X6 router with PON and WLAN status lights")
    }
}

private struct RouterChassis: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + 7, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - 7, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - 4))
        path.addQuadCurve(to: CGPoint(x: rect.maxX - 4, y: rect.maxY), control: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX + 4, y: rect.maxY))
        path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY - 4), control: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

private struct FibreSignalMeter: View {
    let rxPowerDbm: Double?
    let accent: Color
    let primary: Color
    let secondary: Color

    private var isOverloaded: Bool {
        guard let rxPowerDbm else { return false }
        return rxPowerDbm > -8
    }

    private var level: Int {
        guard let rxPowerDbm else { return 0 }
        if rxPowerDbm > -8 { return 1 }
        if rxPowerDbm >= -24 { return 4 }
        if rxPowerDbm > -27 { return 3 }
        if rxPowerDbm > -29 { return 2 }
        return 1
    }

    private var barColor: Color {
        guard let rxPowerDbm else { return accent }
        if rxPowerDbm > -8 || rxPowerDbm <= -27 { return .red }
        if rxPowerDbm < -24 { return .orange }
        return accent
    }

    var body: some View {
        VStack(alignment: .trailing, spacing: 4) {
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(0..<4, id: \.self) { index in
                    Capsule()
                        .fill(index < level ? barColor : barColor.opacity(0.20))
                        .frame(width: 4, height: CGFloat(7 + index * 4))
                }
            }
            Text(rxPowerDbm.map { String(format: "%.2f dBm", $0) } ?? "— dBm")
                .font(.caption2.weight(.semibold).monospacedDigit())
                .foregroundStyle(isOverloaded ? Color.red : (rxPowerDbm == nil ? secondary : primary))
            Text(isOverloaded ? "RX OVERLOAD" : "FIBRE RX")
                .font(.system(size: 8, weight: .bold, design: .rounded))
                .foregroundStyle(isOverloaded ? Color.red : secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Fibre signal")
        .accessibilityValue(
            rxPowerDbm.map {
                isOverloaded
                    ? "Too strong, \(String(format: "%.2f", $0)) dBm"
                    : "\(level) of 4 bars, \(String(format: "%.2f", $0)) dBm"
            } ?? "Unavailable"
        )
    }
}

private struct CompactSpeedCard: View {
    let traffic: TrafficState
    var downloadOverrideMbps: Double? = nil
    var uploadOverrideMbps: Double? = nil
    let activePhase: SpeedTestProgress.Phase?
    let isTestRunning: Bool
    let accent: Color
    let primary: Color
    let secondary: Color
    let isDark: Bool
    @State private var idleDownloadMbps = 0.0
    @State private var idleUploadMbps = 0.0

    private var displayedDownloadMbps: Double { downloadOverrideMbps ?? idleDownloadMbps }
    private var displayedUploadMbps: Double { uploadOverrideMbps ?? idleUploadMbps }
    private var downloadTint: Color {
        isTestRunning && activePhase == .download ? accent : accent.opacity(0.68)
    }
    private var uploadTint: Color {
        isTestRunning && activePhase == .upload ? .green : accent.opacity(0.52)
    }

    var body: some View {
        HStack(spacing: 13) {
            speedMetric(
                title: "Download",
                value: displayedDownloadMbps,
                icon: "arrow.down",
                tint: downloadTint,
                isActive: isTestRunning && activePhase == .download
            )

            Rectangle()
                .fill(primary.opacity(isDark ? 0.16 : 0.12))
                .frame(width: 1, height: 35)

            speedMetric(
                title: "Upload",
                value: displayedUploadMbps,
                icon: "arrow.up",
                tint: uploadTint,
                isActive: isTestRunning && activePhase == .upload
            )
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Live speed")
        .accessibilityValue(
            "Download \(Self.accessibilitySpeed(displayedDownloadMbps)), upload \(Self.accessibilitySpeed(displayedUploadMbps))"
        )
        .onAppear {
            if downloadOverrideMbps == nil { idleDownloadMbps = traffic.downloadMbps }
            if uploadOverrideMbps == nil { idleUploadMbps = traffic.uploadMbps }
        }
        .onChange(of: traffic.downloadMbps) { sample in
            withAnimation(.linear(duration: 0.24)) {
                idleDownloadMbps = smoothedIdleValue(sample, previous: idleDownloadMbps)
            }
        }
        .onChange(of: traffic.uploadMbps) { sample in
            withAnimation(.linear(duration: 0.24)) {
                idleUploadMbps = smoothedIdleValue(sample, previous: idleUploadMbps)
            }
        }
        .onChange(of: downloadOverrideMbps) { override in
            if override == nil { idleDownloadMbps = traffic.downloadMbps }
        }
        .onChange(of: uploadOverrideMbps) { override in
            if override == nil { idleUploadMbps = traffic.uploadMbps }
        }
    }

    private func speedMetric(title: String, value: Double, icon: String, tint: Color, isActive: Bool) -> some View {
        HStack(spacing: 9) {
            Image(systemName: icon)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(tint)
                .frame(width: 30, height: 30)
                .background(tint.opacity(0.12), in: Circle())

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.caption)
                    .foregroundStyle(secondary)
                Text(value >= 1 ? String(format: value >= 100 ? "%.0f" : "%.1f", value) : String(format: "%.0f", value * 1_000))
                    .font(.system(.title3, design: .rounded).weight(.bold))
                    .foregroundStyle(isActive ? tint : primary)
                    .monospacedDigit()
                    .tracking(-0.3)
                    .transaction { $0.animation = nil }
                Text(value >= 1 ? "Mbps" : "Kbps")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private static func accessibilitySpeed(_ mbps: Double) -> String {
        if mbps < 1 { return String(format: "%.0f kilobits per second", mbps * 1_000) }
        return String(format: "%.1f megabits per second", mbps)
    }

    private func smoothedIdleValue(_ sample: Double, previous: Double) -> Double {
        if sample <= 0 { return 0 }
        return previous == 0 ? sample : previous * 0.72 + sample * 0.28
    }
}

private struct HomeSpeedTestSummaryCard: View {
    @ObservedObject var viewModel: MonitorViewModel
    @ObservedObject var coordinator: SpeedTestCoordinator
    let openSpeedTab: () -> Void
    let quickRunTest: () -> Void
    @Environment(\.linkWaveThemePalette) private var palette
    @Environment(\.colorScheme) private var colorScheme

    private var latestRecord: SpeedTestRecord? {
        coordinator.completedRecord ?? viewModel.activeSpeedTestRecord ?? viewModel.speedHistory.first
    }

    private var subtitleText: String {
        if coordinator.isRunning {
            return coordinator.phase.rawValue
        }
        guard let record = latestRecord else {
            return viewModel.canRunSpeedTest ? "Tap GO to benchmark your fibre" : "Connect to Wi-Fi to run"
        }
        let relative = record.timestamp.formatted(.relative(presentation: .named))
        if let server = record.server {
            return "\(server.displayName) · \(relative)"
        }
        return relative
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 10) {
                Image(systemName: "bolt.circle.fill")
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(palette.textAccent)
                    .frame(width: 34, height: 34)
                    .background(
                        palette.textAccent.opacity(colorScheme == .dark ? 0.16 : 0.12),
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                    )

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text("Speed Test")
                            .font(.subheadline.weight(.semibold))
                            .linkWaveText(.primary)
                        if !coordinator.isRunning, let record = latestRecord {
                            Text(record.grade.rawValue)
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(record.grade.tintColor)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1.5)
                                .background(record.grade.tintColor.opacity(0.16), in: Capsule())
                        }
                    }
                    Text(subtitleText)
                        .font(.caption2)
                        .linkWaveText(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                Button {
                    Haptics.impact()
                    quickRunTest()
                } label: {
                    Text(coordinator.isRunning ? "Live" : "GO")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(colorScheme == .dark ? Color.black : Color.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .background(
                            viewModel.canRunSpeedTest || coordinator.isRunning
                                ? palette.textAccent
                                : palette.textSecondary.color.opacity(0.4),
                            in: Capsule()
                        )
                }
                .buttonStyle(.plain)
                .disabled(!viewModel.settings.isConfigured || (!viewModel.canRunSpeedTest && !coordinator.isRunning))
            }

            if let record = latestRecord {
                HStack(spacing: 8) {
                    summaryMetricCell(title: "Down", value: String(format: "%.1f", record.downMbps), unit: "Mbps")
                    summaryMetricCell(title: "Up", value: String(format: "%.1f", record.upMbps), unit: "Mbps")
                    summaryMetricCell(title: "Ping", value: "\(Int(record.pingMs.rounded()))", unit: "ms")
                }
            }
        }
        .padding(14)
        .linkWaveGlassCard()
        .monospacedDigit()
        .contentShape(Rectangle())
        .onTapGesture {
            Haptics.impact()
            openSpeedTab()
        }
        .accessibilityElement(children: .contain)
    }

    private func summaryMetricCell(title: String, value: String, unit: String) -> some View {
        VStack(spacing: 2) {
            Text(title)
                .font(.caption2)
                .linkWaveText(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(value)
                    .font(.subheadline.weight(.bold))
                    .linkWaveText(.primary)
                Text(unit)
                    .font(.caption2)
                    .linkWaveText(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 7)
        .background(
            palette.textPrimary.color.opacity(colorScheme == .dark ? 0.06 : 0.04),
            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
        )
    }
}
private struct HomeSummaryRow: View {
    let summary: DataUsageSummary
    let onlineCount: Int
    let offlineCount: Int
    let openUsage: () -> Void
    let openClients: () -> Void
    @Environment(\.linkWaveThemePalette) private var palette
    @Environment(\.colorScheme) private var colorScheme

    private var todayTotalBytes: UInt64 {
        let (total, overflow) = summary.todayDownloadBytes.addingReportingOverflow(summary.todayUploadBytes)
        return overflow ? UInt64.max : total
    }

    private var todayTotalGb: Double {
        Double(todayTotalBytes) / 1_000_000_000
    }

    private var avgCompletedDayGb: Double {
        let calendar = Calendar.current
        let completedDays = summary.historicalDailyHistory.filter {
            !calendar.isDateInToday($0.date) && !$0.isPartial && $0.totalBytes != nil
        }
        guard !completedDays.isEmpty else { return 50.0 }
        let totalGb = completedDays.reduce(0.0) { total, point in
            total + Double(point.totalBytes ?? 0) / 1_000_000_000
        }
        return totalGb / Double(completedDays.count)
    }

    private var dailyPaceCeiling: Double {
        max(max(30.0, avgCompletedDayGb * 1.6), todayTotalGb * 1.12)
    }

    private var todayUsageProgress: Double {
        min(0.95, max(0.08, todayTotalGb / dailyPaceCeiling))
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Button(action: openUsage) {
                VStack(alignment: .leading, spacing: 9) {
                    Text("Today's Usage")
                        .font(.caption.weight(.semibold))
                        .linkWaveText(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    HStack(spacing: 7) {
                        CircularStatRing(
                            progress: todayUsageProgress,
                            tint: palette.textAccent,
                            showsUsageBars: true,
                            foreground: palette.textPrimary.color
                        )
                        Text(Self.formatGB(todayTotalBytes))
                            .font(.system(.title3, design: .rounded).weight(.bold))
                            .monospacedDigit()
                            .tracking(-0.35)
                            .lineLimit(1)
                            .minimumScaleFactor(0.72)
                            .contentTransition(.numericText())
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        usageLine(label: "Down", value: Self.formatGB(summary.todayDownloadBytes), icon: "arrow.down", tint: palette.textAccent)
                        usageLine(label: "Up", value: Self.formatUpload(summary.todayUploadBytes), icon: "arrow.up", tint: palette.textSecondary.color)
                    }
                    Spacer(minLength: 0)
                    HStack(spacing: 4) {
                        Image(systemName: "calendar")
                            .font(.system(size: 9, weight: .semibold))
                        Text("Month")
                        Spacer(minLength: 2)
                        Text(Self.formatGB(monthTotalBytes))
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.68)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(palette.textAccent)
                    }
                    .font(.system(size: 9, weight: .medium, design: .rounded))
                    .foregroundStyle(palette.textSecondary.color)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 7)
                    .background(neutralPillFill, in: Capsule())
                }
                .frame(maxWidth: .infinity, minHeight: 146, alignment: .topLeading)
                .linkWaveGlassCard(padding: 12)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Today's usage, \(Self.formatGB(todayTotalBytes)). Open Usage tab.")

            Button(action: openClients) {
                VStack(alignment: .leading, spacing: 9) {
                    Text("Connected Devices")
                        .font(.caption.weight(.semibold))
                        .linkWaveText(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    HStack(spacing: 6) {
                        CircularStatRing(
                            progress: deviceTotalCount == 0 ? 0 : Double(onlineCount) / Double(deviceTotalCount),
                            tint: .green,
                            symbol: "laptopcomputer"
                        )
                        Text("\(onlineCount) online")
                            .font(.system(.title3, design: .rounded).weight(.bold))
                            .monospacedDigit()
                            .tracking(-0.3)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    Text("\(offlineCount) offline")
                        .font(.caption2.monospacedDigit())
                        .linkWaveText(.secondary)
                    Spacer(minLength: 0)
                    HStack(spacing: 4) {
                        Image(systemName: "person.2")
                            .font(.system(size: 9, weight: .semibold))
                        Text("View Clients")
                        Spacer(minLength: 2)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(palette.textAccent)
                    }
                    .font(.system(size: 9, weight: .medium, design: .rounded))
                    .foregroundStyle(palette.textSecondary.color)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 7)
                    .background(neutralPillFill, in: Capsule())
                }
                .frame(maxWidth: .infinity, minHeight: 146, alignment: .topLeading)
                .linkWaveGlassCard(padding: 12)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Connected devices, \(onlineCount) online and \(offlineCount) offline. Open Clients tab.")
        }
        .frame(maxWidth: .infinity, alignment: .top)
    }

    private var deviceTotalCount: Int {
        max(0, onlineCount) + max(0, offlineCount)
    }

    private var neutralPillFill: Color {
        palette.backgroundTertiary.opacity(colorScheme == .dark ? 0.62 : 0.68)
    }

    private static func formatGB(_ bytes: UInt64) -> String {
        String(format: "%.2f GB", Double(bytes) / 1_000_000_000)
    }

    private static func formatUpload(_ bytes: UInt64) -> String {
        if bytes < 1_000_000_000 {
            return String(format: "%.0f MB", Double(bytes) / 1_000_000)
        }
        return formatGB(bytes)
    }

    private var monthTotalBytes: UInt64 {
        let (total, overflow) = summary.monthDownloadBytes.addingReportingOverflow(summary.monthUploadBytes)
        return overflow ? UInt64.max : total
    }

    private func usageLine(label: String, value: String, icon: String, tint: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 8, weight: .bold))
            Text(label)
                .font(.system(size: 9, weight: .medium, design: .rounded))
            Text(value)
                .font(.system(size: 9, weight: .medium, design: .rounded).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Spacer(minLength: 0)
        }
        .foregroundStyle(tint)
    }
}

private struct CircularStatRing: View {
    let progress: Double
    let tint: Color
    var symbol: String?
    var showsUsageBars = false
    var foreground: Color = .primary

    var body: some View {
        ZStack {
            Circle()
                .stroke(tint.opacity(0.18), lineWidth: 3)
            Circle()
                .trim(from: 0, to: min(max(progress, 0), 1))
                .stroke(tint, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.easeOut(duration: 0.3), value: progress)
            if showsUsageBars {
                HStack(alignment: .bottom, spacing: 2) {
                    ForEach(0..<3, id: \.self) { index in
                        Capsule()
                            .fill(foreground)
                            .frame(width: 3, height: CGFloat(6 + index * 3))
                    }
                }
            } else if let symbol {
                Image(systemName: symbol)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(tint)
            }
        }
        .frame(width: 32, height: 32)
        .accessibilityHidden(true)
    }
}

private struct MetricsTileGrid: View {
    @ObservedObject var viewModel: MonitorViewModel
    @Environment(\.linkWaveThemePalette) private var palette

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    var body: some View {
        let wan = viewModel.wan
        let optical = viewModel.optical
        let health = viewModel.health

        LazyVGrid(columns: columns, spacing: 12) {
            MetricTile(
                icon: "globe",
                iconTint: wan.isConnected ? .green : .orange,
                title: "WAN IP",
                value: wan.ipAddress.isEmpty ? "—" : wan.ipAddress,
                pill: wan.isCarrierNat ? ("CGNAT", .orange) : (wan.isConnected ? ("Up", .green) : nil),
                subtitle: [wan.connectionType, wan.vlanId.isEmpty ? "" : "VLAN \(wan.vlanId)"]
                    .filter { !$0.isEmpty }
                    .joined(separator: " · ")
            )

            MetricTile(
                icon: "clock.arrow.circlepath",
                iconTint: palette.textAccent,
                title: wan.connectionType == "IPoE" ? "WAN Uptime" : "PPPoE Uptime",
                value: InternetCard.uptime(wan.uptimeSeconds),
                subtitle: wan.connectionStatus.isEmpty ? nil : wan.connectionStatus
            )

            if let ontUptime = health.uptimeSeconds, ontUptime > 0 {
                MetricTile(
                    icon: "timer",
                    iconTint: palette.textAccent.opacity(0.72),
                    title: "ONT Uptime",
                    value: InternetCard.uptime(ontUptime),
                    subtitle: health.model.isEmpty ? nil : health.model
                )
            }

            if let tx = optical.txPowerDbm {
                MetricTile(
                    icon: "arrow.up.forward.circle",
                    iconTint: .purple,
                    title: "Tx Laser Power",
                    value: String(format: "%.2f dBm", tx),
                    subtitle: optical.temperatureC.map { String(format: "Temp %.0f °C", $0) }
                )
            } else if let temp = optical.temperatureC {
                MetricTile(
                    icon: "thermometer.medium",
                    iconTint: .orange,
                    title: "Optics Temp",
                    value: String(format: "%.0f °C", temp)
                )
            }

            Button {
                viewModel.selectedTab = .clients
            } label: {
                MetricTile(
                    icon: "laptopcomputer.and.iphone",
                    iconTint: palette.textAccent,
                    title: "Active Devices",
                    value: "\(viewModel.onlineDevices.count)",
                    pill: ("Clients", palette.textAccent),
                    subtitle: viewModel.devices.count > viewModel.onlineDevices.count
                        ? "\(viewModel.devices.count - viewModel.onlineDevices.count) offline"
                        : "Tap to view all"
                )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Active devices: \(viewModel.onlineDevices.count). Open Clients tab.")
        }
    }
}

private struct WanExtrasCard: View {
    let wan: WanInfo

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
            if !wan.gateway.isEmpty {
                Readout(label: "Gateway", value: wan.gateway)
            }
            if !wan.dnsServers.isEmpty {
                Readout(label: "ISP DNS", value: wan.dnsServers.joined(separator: ", "))
            }
        }
        .linkWaveGlassCard()
    }
}

private struct RebootSection: View {
    let isEnabled: Bool
    let action: () -> Void

    var body: some View {
        Button(role: .destructive, action: action) {
            Label("Restart Fibre Router", systemImage: "power")
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
        }
        .liquidGlassActionButton(tint: .red)
        .disabled(!isEnabled)
        .padding(.top, 4)
        .accessibilityHint("Shows a confirmation prompt before restarting the router")
    }
}

private struct NoRouterCard: View {
    let openSettings: () -> Void
    @Environment(\.linkWaveThemePalette) private var palette

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "wifi.router")
                .font(.system(size: 40))
                .foregroundColor(palette.textAccent)
            Text("No Router Configured")
                .font(.headline)
            Text("Add a Huawei OptiXstar router profile in Settings to start live fibre monitoring.")
                .font(.subheadline)
                .linkWaveText(.secondary)
                .multilineTextAlignment(.center)
            Button("Open Settings", action: openSettings)
                .liquidGlassActionButton()
        }
        .frame(maxWidth: .infinity)
        .linkWaveGlassCard()
    }
}

private struct ErrorBanner: View {
    let message: String
    let suggestFallback: Bool
    let onTryFallback: () -> Void
    let openSettings: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundColor(.orange)
                Text(message)
                    .font(.caption)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button("Settings", action: openSettings)
                    .font(.caption.weight(.semibold))
            }
            if suggestFallback {
                Button("Try 192.168.100.1", action: onTryFallback)
                    .font(.caption.weight(.semibold))
                    .liquidGlassSmallButton()
            }
        }
        .linkWaveGlassCard(padding: 12)
    }
}
