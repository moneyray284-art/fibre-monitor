import SwiftUI

public struct SpeedTabView: View {
    @ObservedObject var viewModel: MonitorViewModel
    @ObservedObject var coordinator: SpeedTestCoordinator
    @State private var selectedActivity: SpeedTestActivity?
    @State private var pulseExpanded = false
    @State private var detectSpinAngle = 0.0
    @State private var viewportWidth: CGFloat = 0
    @Environment(\.linkWaveThemePalette) private var palette
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    private var usesTwoColumnLayout: Bool {
        horizontalSizeClass == .regular
            && (viewportWidth == 0 ? LinkWaveDevice.isPad : viewportWidth >= 740)
            && !coordinator.isRunning
            && (displayedRecord != nil || !viewModel.speedHistory.isEmpty)
    }

    public init(viewModel: MonitorViewModel, coordinator: SpeedTestCoordinator) {
        self.viewModel = viewModel
        self.coordinator = coordinator
    }

    private var inspectedRecord: SpeedTestRecord? {
        viewModel.speedHistory.first { $0.id == coordinator.inspectedHistoryID }
    }

    private var displayedRecord: SpeedTestRecord? {
        inspectedRecord ?? coordinator.completedRecord ?? viewModel.activeSpeedTestRecord ?? viewModel.speedHistory.first
    }

    private var isInspectingSavedRun: Bool { inspectedRecord != nil }

    private var activeServer: SpeedTestServerInfo? {
        if coordinator.isRunning {
            return coordinator.activeServer
        }
        return inspectedRecord?.server ?? coordinator.completedRecord?.server ?? displayedRecord?.server
    }

    private var topDownText: String {
        if coordinator.isRunning {
            switch coordinator.phase {
            case .download:
                if let down = coordinator.liveDownloadMbps, down > 0 {
                    return String(format: "%.1f", down)
                }
                return "—"
            case .upload:
                if let down = coordinator.liveDownloadMbps, down > 0 {
                    return String(format: "%.1f", down)
                }
                return "—"
            case .detecting, .ping, .idle:
                return "—"
            }
        }
        guard let record = displayedRecord else { return "—" }
        return String(format: "%.1f", record.downMbps)
    }

    private var topUpText: String {
        if coordinator.isRunning {
            if coordinator.phase == .upload, let up = coordinator.liveUploadMbps, up > 0 {
                return String(format: "%.1f", up)
            }
            return "—"
        }
        guard let record = displayedRecord else { return "—" }
        return String(format: "%.1f", record.upMbps)
    }

    private var topPingText: String {
        if coordinator.isRunning {
            guard let ping = coordinator.measuredPingMs else { return "—" }
            return "\(Int(ping.rounded())) ms"
        }
        guard let record = displayedRecord else { return "—" }
        return "\(Int(record.pingMs.rounded())) ms"
    }

    private var topJitterText: String {
        if coordinator.isRunning {
            guard let jitter = coordinator.measuredJitterMs else { return "Jitter —" }
            return String(format: "Jitter %.1f ms", jitter)
        }
        guard let record = displayedRecord else { return "Jitter —" }
        return String(format: "Jitter %.1f ms", record.jitterMs)
    }

    private var downLoadedPingMs: Double? {
        coordinator.isRunning ? coordinator.measuredDownloadLoadedPingMs : displayedRecord?.downloadLoadedPingMs
    }

    private var upLoadedPingMs: Double? {
        coordinator.isRunning ? coordinator.measuredUploadLoadedPingMs : displayedRecord?.uploadLoadedPingMs
    }

    private var statusChipText: String {
        switch coordinator.phase {
        case .idle:
            if !viewModel.isConnectedToWiFi { return "No Wi-Fi" }
            if !viewModel.hasInternetPath { return "Offline" }
            return coordinator.hasCompletedRun ? "Complete" : "Wi-Fi Ready"
        case .detecting:
            return "Detecting"
        case .ping:
            return "Ping"
        case .download:
            return "Download"
        case .upload:
            return "Upload"
        }
    }

    private var statusChipColor: Color {
        if !viewModel.canRunSpeedTest && !coordinator.isRunning { return .orange }
        switch coordinator.phase {
        case .idle: return .green
        case .detecting, .download: return palette.textAccent
        case .ping: return .green
        case .upload: return .purple
        }
    }

    private var showsDialStage: Bool {
        coordinator.phase == .ping
            || coordinator.phase == .download
            || coordinator.phase == .upload
            || coordinator.hasCompletedRun
            || isInspectingSavedRun
    }

    private var dialMode: SpeedometerDialMode {
        switch coordinator.phase {
        case .ping: return .ping
        case .upload: return .upload
        case .download, .idle, .detecting: return .download
        }
    }

    private var dialValue: Double {
        if coordinator.isRunning {
            switch coordinator.phase {
            case .ping:
                return coordinator.measuredPingMs ?? 0
            case .download:
                return coordinator.liveDownloadMbps ?? 0
            case .upload:
                return coordinator.liveUploadMbps ?? 0
            case .detecting, .idle:
                return 0
            }
        }
        return displayedRecord?.downMbps ?? 0
    }

    private var dialUnit: String {
        if coordinator.isRunning && coordinator.phase == .ping {
            return "ms"
        }
        if !coordinator.isRunning && (coordinator.hasCompletedRun || isInspectingSavedRun) {
            return "Mbps Down"
        }
        return "Mbps"
    }

    private var dialPhaseTitle: String {
        if coordinator.isRunning {
            switch coordinator.phase {
            case .ping: return "Latency"
            case .download: return "Download"
            case .upload: return "Upload"
            case .detecting: return "Detecting"
            case .idle: return "Ready"
            }
        }
        if isInspectingSavedRun { return "Saved Run · Download" }
        return "Test Complete"
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: usesTwoColumnLayout ? 16 : 14) {
                    topMetricsBar

                    if let errorMessage = coordinator.errorMessage {
                        errorBanner(errorMessage)
                    }

                    if usesTwoColumnLayout {
                        HStack(alignment: .top, spacing: 16) {
                            VStack(spacing: 16) {
                                centerStageCard
                                connectionAndServerCard
                            }
                            .frame(maxWidth: .infinity, alignment: .top)

                            VStack(spacing: 16) {
                                if let record = displayedRecord {
                                    activityReadinessCard(for: record)
                                }
                                if !viewModel.speedHistory.isEmpty {
                                    recentTestsCard
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .top)
                        }
                    } else {
                        centerStageCard

                        connectionAndServerCard

                        if !coordinator.isRunning, let record = displayedRecord {
                            activityReadinessCard(for: record)
                        }

                        if !coordinator.isRunning, !viewModel.speedHistory.isEmpty {
                            recentTestsCard
                        }
                    }
                }
                .linkWaveAdaptiveContainer(maxWidth: usesTwoColumnLayout ? 1040 : 680)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
            .linkWaveTrackWidth($viewportWidth)
            .background { LiquidGlassBackground() }
            .liquidGlassScrollEdges()
            .alwaysScrollBounce()
            .navigationTitle("Speed")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                StandaloneTopBarTrailingItem(content: AnyView(
                    HStack(spacing: 6) {
                        Circle()
                            .fill(statusChipColor)
                            .frame(width: 7, height: 7)
                        Text(statusChipText)
                            .font(.caption.weight(.semibold))
                            .linkWaveText(.primary)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(
                        palette.textPrimary.color.opacity(colorScheme == .dark ? 0.08 : 0.06),
                        in: Capsule()
                    )
                    .fixedSize()
                ))
            }
        }
        .monospacedDigit()
    }

    // MARK: - Top Summary Bar

    private var topMetricsBar: some View {
        HStack(spacing: 0) {
            topMetricColumn(
                label: "↓ Down",
                value: topDownText,
                subtitle: "Mbps",
                tint: palette.textAccent,
                isActive: coordinator.isRunning && coordinator.phase == .download
            )

            Rectangle()
                .fill(palette.textPrimary.color.opacity(colorScheme == .dark ? 0.14 : 0.10))
                .frame(width: 1, height: 38)

            topMetricColumn(
                label: "↑ Up",
                value: topUpText,
                subtitle: "Mbps",
                tint: .purple,
                isActive: coordinator.isRunning && coordinator.phase == .upload
            )

            Rectangle()
                .fill(palette.textPrimary.color.opacity(colorScheme == .dark ? 0.14 : 0.10))
                .frame(width: 1, height: 38)

            topMetricColumn(
                label: "Ping",
                value: topPingText,
                subtitle: topJitterText,
                tint: .green,
                isActive: coordinator.isRunning && coordinator.phase == .ping
            )
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 6)
        .linkWaveGlassCard()
    }

    private func topMetricColumn(
        label: String,
        value: String,
        subtitle: String,
        tint: Color,
        isActive: Bool
    ) -> some View {
        VStack(spacing: 3) {
            Text(label)
                .font(.caption2.weight(.bold))
                .foregroundStyle(isActive ? tint : tint.opacity(0.85))
                .textCase(.uppercase)
            Text(value)
                .font(.title3.weight(.bold))
                .linkWaveText(.primary)
                .contentTransition(.numericText())
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(subtitle)
                .font(.caption2)
                .linkWaveText(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Center Stage (GO / Detecting / Classic Needle Dial)

    private var centerStageCard: some View {
        VStack(spacing: 12) {
            if coordinator.phase == .detecting {
                detectingServerStage
            } else if showsDialStage {
                dialStage
            } else {
                idleGoStage
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 18)
        .padding(.horizontal, 16)
        .linkWaveGlassCard()
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: coordinator.phase)
    }

    private var idleGoStage: some View {
        VStack(spacing: 18) {
            ZStack {
                if !reduceMotion && viewModel.canRunSpeedTest {
                    Circle()
                        .stroke(palette.textAccent.opacity(pulseExpanded ? 0.0 : 0.55), lineWidth: 2)
                        .frame(width: 158, height: 158)
                        .scaleEffect(pulseExpanded ? 1.18 : 0.96)
                        .onAppear {
                            withAnimation(.easeOut(duration: 2.1).repeatForever(autoreverses: false)) {
                                pulseExpanded = true
                            }
                        }
                        .onDisappear { pulseExpanded = false }
                }

                Button {
                    Haptics.impact()
                    coordinator.startSpeedTest()
                } label: {
                    VStack(spacing: 4) {
                        Text("GO")
                            .font(.system(size: 36, weight: .heavy, design: .rounded))
                            .tracking(2)
                            .foregroundStyle(viewModel.canRunSpeedTest ? palette.textAccent : palette.textSecondary.color)
                        Text(viewModel.canRunSpeedTest ? "Tap to test" : "Wi-Fi required")
                            .font(.caption2.weight(.medium))
                            .linkWaveText(.secondary)
                    }
                    .frame(width: 154, height: 154)
                    .background(
                        Circle()
                            .fill(
                                LinearGradient(
                                    colors: [
                                        palette.textAccent.opacity(colorScheme == .dark ? 0.20 : 0.14),
                                        palette.textAccent.opacity(colorScheme == .dark ? 0.06 : 0.04)
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                    )
                    .overlay(
                        Circle()
                            .stroke(
                                viewModel.canRunSpeedTest ? palette.textAccent : palette.textSecondary.color.opacity(0.4),
                                lineWidth: 2.5
                            )
                    )
                    .shadow(color: palette.textAccent.opacity(viewModel.canRunSpeedTest ? 0.22 : 0), radius: 22, y: 6)
                }
                .buttonStyle(.plain)
                .disabled(!viewModel.settings.isConfigured || !viewModel.canRunSpeedTest)
            }
            .padding(.top, 8)

            if let record = displayedRecord {
                HStack(spacing: 6) {
                    Text(String(format: "Last run: ↓ %.1f · ↑ %.1f Mbps · %d ms", record.downMbps, record.upMbps, Int(record.pingMs.rounded())))
                        .font(.caption)
                        .linkWaveText(.secondary)
                    gradePill(record.grade)
                }
            } else {
                Text("Auto-selects the lowest-latency local server")
                    .font(.caption)
                    .linkWaveText(.secondary)
            }
        }
        .padding(.vertical, 8)
    }

    private var detectingServerStage: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle()
                    .stroke(palette.textAccent.opacity(0.18), lineWidth: 3)
                    .frame(width: 88, height: 88)

                Circle()
                    .trim(from: 0, to: 0.30)
                    .stroke(palette.textAccent, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .frame(width: 88, height: 88)
                    .rotationEffect(.degrees(detectSpinAngle))
                    .onAppear {
                        guard !reduceMotion else { return }
                        detectSpinAngle = 0
                        withAnimation(.linear(duration: 1.0).repeatForever(autoreverses: false)) {
                            detectSpinAngle = 360
                        }
                    }

                Image(systemName: "bolt.circle")
                    .font(.system(size: 32, weight: .semibold))
                    .foregroundStyle(palette.textAccent)
            }
            .padding(.top, 10)

            VStack(spacing: 4) {
                Text("Detecting optimal server…")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.textAccent)
                Text(coordinator.progress.detail.isEmpty ? "Probing Cloudflare, Fast.com & Apple CDN" : coordinator.progress.detail)
                    .font(.caption)
                    .linkWaveText(.secondary)
                    .multilineTextAlignment(.center)
            }

            Button {
                Haptics.impact()
                coordinator.cancelSpeedTest()
            } label: {
                Text("Cancel")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.red)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 7)
                    .background(Color.red.opacity(0.14), in: Capsule())
            }
            .buttonStyle(.plain)
            .padding(.bottom, 4)
        }
        .padding(.vertical, 12)
    }

    private var dialStage: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                Text(dialPhaseTitle)
                    .font(.caption.weight(.bold))
                    .textCase(.uppercase)
                    .tracking(0.8)
                    .foregroundStyle(dialMode.accentColor(fallback: palette.textAccent))
                if !coordinator.isRunning, let record = displayedRecord {
                    gradePill(record.grade)
                }
            }

            ClassicNeedleSpeedometerView(
                value: dialValue,
                unit: dialUnit,
                mode: dialMode,
                accentColor: dialMode.accentColor(fallback: palette.textAccent),
                primaryColor: palette.textPrimary.color,
                secondaryColor: palette.textSecondary.color,
                isDark: colorScheme == .dark
            )
            .frame(height: horizontalSizeClass == .regular ? 236 : 204)
            .animation(
                reduceMotion ? nil : .interactiveSpring(response: 0.28, dampingFraction: 0.82),
                value: dialValue
            )

            // Loaded Ping (Bufferbloat) Row
            HStack(spacing: 10) {
                loadedPingPill(
                    title: "Down Ping",
                    valueMs: downLoadedPingMs,
                    tint: palette.textAccent
                )
                loadedPingPill(
                    title: "Up Ping",
                    valueMs: upLoadedPingMs,
                    tint: .purple
                )
            }

            // Primary Action Button
            if coordinator.isRunning {
                Button {
                    Haptics.impact()
                    coordinator.cancelSpeedTest()
                } label: {
                    Text("Stop Test")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.red)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(Color.red.opacity(0.14), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(Color.red.opacity(0.28), lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
                .padding(.top, 2)
            } else {
                Button {
                    Haptics.impact()
                    coordinator.startSpeedTest()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.clockwise")
                            .font(.caption.weight(.bold))
                        Text(isInspectingSavedRun ? "Run New Test" : "Test Again")
                            .font(.subheadline.weight(.bold))
                    }
                    .foregroundStyle(colorScheme == .dark ? Color.black : Color.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(palette.textAccent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(!viewModel.settings.isConfigured || !viewModel.canRunSpeedTest)
                .padding(.top, 2)
            }
        }
    }

    private func loadedPingPill(title: String, valueMs: Double?, tint: Color) -> some View {
        HStack(spacing: 5) {
            Text(title)
                .font(.caption2)
                .linkWaveText(.secondary)
            Text(valueMs.map { "\(Int($0.rounded())) ms" } ?? "—")
                .font(.caption.weight(.semibold))
                .foregroundStyle(valueMs == nil ? palette.textSecondary.color : tint)
                .contentTransition(.numericText())
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 7)
        .padding(.horizontal, 10)
        .background(
            palette.textPrimary.color.opacity(colorScheme == .dark ? 0.07 : 0.05),
            in: RoundedRectangle(cornerRadius: 11, style: .continuous)
        )
    }

    // MARK: - Connection & Detected Server Card

    private var connectionAndServerCard: some View {
        HStack(spacing: 12) {
            HStack(alignment: .top, spacing: 9) {
                Image(systemName: "wifi")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.textAccent)
                    .frame(width: 32, height: 32)
                    .background(
                        palette.textPrimary.color.opacity(colorScheme == .dark ? 0.08 : 0.06),
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                    )
                VStack(alignment: .leading, spacing: 2) {
                    Text("Connection")
                        .font(.caption2)
                        .linkWaveText(.secondary)
                    Text(activeServer?.ispName ?? (viewModel.health.model.isEmpty ? "Wi-Fi Fibre" : viewModel.health.model))
                        .font(.caption.weight(.semibold))
                        .linkWaveText(.primary)
                        .lineLimit(1)
                    Text(activeServer?.clientLocation ?? (viewModel.isConnectedToWiFi ? "Wi-Fi Connected" : "Offline"))
                        .font(.caption2)
                        .linkWaveText(.secondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(alignment: .top, spacing: 9) {
                Image(systemName: "globe")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.textAccent)
                    .frame(width: 32, height: 32)
                    .background(
                        palette.textAccent.opacity(colorScheme == .dark ? 0.16 : 0.12),
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                    )
                VStack(alignment: .leading, spacing: 2) {
                    Text("Test Server")
                        .font(.caption2)
                        .linkWaveText(.secondary)
                    Text(coordinator.phase == .detecting ? "Detecting…" : (activeServer?.provider ?? "Auto"))
                        .font(.caption.weight(.semibold))
                        .linkWaveText(.primary)
                        .lineLimit(1)
                    Text(coordinator.phase == .detecting ? "Comparing PoPs" : (activeServer?.location ?? "Lowest RTT"))
                        .font(.caption2)
                        .linkWaveText(.secondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(13)
        .linkWaveGlassCard()
    }

    // MARK: - Activity Readiness

    private func activityReadinessCard(for record: SpeedTestRecord) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Activity Readiness")
                    .font(.caption.weight(.semibold))
                    .textCase(.uppercase)
                    .tracking(0.6)
                    .linkWaveText(.secondary)
                Spacer()
                if isInspectingSavedRun {
                    Text("Saved run")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(palette.textAccent)
                }
            }

            HStack(spacing: 8) {
                ForEach(SpeedTestActivity.allCases) { activity in
                    let tier = ActivityStrengthTier.rating(for: activity, record: record)
                    let isSelected = selectedActivity == activity
                    Button {
                        Haptics.impact()
                        selectedActivity = isSelected ? nil : activity
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: activity.symbol)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(tier.color)
                            Text(activity.shortTitle)
                                .font(.caption2.weight(.semibold))
                                .linkWaveText(.primary)
                                .lineLimit(1)
                            Text(tier.title)
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(tier.color)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .padding(.horizontal, 4)
                        .background(
                            palette.textPrimary.color.opacity(isSelected ? 0.13 : (colorScheme == .dark ? 0.06 : 0.04)),
                            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(isSelected ? tier.color.opacity(0.6) : .clear, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }

            if let activity = selectedActivity {
                let tier = ActivityStrengthTier.rating(for: activity, record: record)
                Text(activity.explanation(for: tier, record: record))
                    .font(.caption2)
                    .linkWaveText(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .linkWaveGlassCard()
    }

    // MARK: - Recent Tests History

    private var recentTestsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Recent Tests")
                    .font(.caption.weight(.semibold))
                    .textCase(.uppercase)
                    .tracking(0.6)
                    .linkWaveText(.secondary)
                Spacer()
                Button("Clear") {
                    Haptics.impact()
                    coordinator.inspectedHistoryID = nil
                    viewModel.clearSpeedTestHistory()
                }
                .font(.caption2.weight(.semibold))
                .foregroundStyle(palette.textSecondary.color)
                .buttonStyle(.plain)
            }

            VStack(spacing: 8) {
                ForEach(viewModel.speedHistory) { record in
                    let isSelected = coordinator.inspectedHistoryID == record.id
                    Button {
                        Haptics.impact()
                        coordinator.inspectedHistoryID = isSelected ? nil : record.id
                    } label: {
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(String(format: "↓ %.1f · ↑ %.1f Mbps", record.downMbps, record.upMbps))
                                    .font(.caption.weight(.semibold))
                                    .linkWaveText(.primary)
                                Text(historySubtitle(for: record))
                                    .font(.caption2)
                                    .linkWaveText(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 4)
                            VStack(alignment: .trailing, spacing: 2) {
                                Text("\(Int(record.pingMs.rounded())) ms")
                                    .font(.caption.weight(.semibold))
                                    .linkWaveText(.primary)
                                gradePill(record.grade)
                            }
                        }
                        .padding(.horizontal, 11)
                        .padding(.vertical, 9)
                        .background(
                            palette.textPrimary.color.opacity(colorScheme == .dark ? 0.06 : 0.04),
                            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(isSelected ? palette.textAccent.opacity(0.7) : .clear, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(14)
        .linkWaveGlassCard()
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.orange)
                .padding(.top, 1)
            Text(message)
                .font(.caption)
                .foregroundStyle(.orange)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button("Retry") {
                Haptics.impact()
                coordinator.startSpeedTest()
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(palette.textAccent)
            .buttonStyle(.plain)
            .disabled(!viewModel.settings.isConfigured || !viewModel.canRunSpeedTest)
        }
        .padding(13)
        .linkWaveGlassCard()
    }

    private func historySubtitle(for record: SpeedTestRecord) -> String {
        let relative = record.timestamp.formatted(.relative(presentation: .named))
        if let server = record.server {
            return "\(relative) · \(server.displayName)"
        }
        return relative
    }

    private func gradePill(_ grade: SpeedTestGrade) -> some View {
        let color = grade.tintColor
        return Text(grade.rawValue)
            .font(.caption2.weight(.bold))
            .foregroundStyle(color)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(color.opacity(0.16), in: Capsule())
    }
}

// MARK: - Classic Needle Speedometer Dial (Animatable 60/120Hz)

private enum SpeedometerDialMode {
    case ping
    case download
    case upload

    func accentColor(fallback: Color) -> Color {
        switch self {
        case .ping: return .green
        case .download: return fallback
        case .upload: return .purple
        }
    }
}

private struct ClassicNeedleSpeedometerView: View, Animatable {
    var value: Double
    let unit: String
    let mode: SpeedometerDialMode
    let accentColor: Color
    let primaryColor: Color
    let secondaryColor: Color
    let isDark: Bool

    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    private static let stops: [Double] = [0, 10, 50, 100, 250, 500, 1000]
    private static let stopLabels = ["0", "10", "50", "100", "250", "500", "1G"]
    private static let startDeg: Double = 150
    private static let sweepDeg: Double = 240

    private var fraction: Double {
        if mode == .ping { return 0 }
        return Self.speedToFraction(value)
    }

    static func speedToFraction(_ mbps: Double) -> Double {
        guard mbps > 0 else { return 0 }
        if mbps >= 1000 { return 1 }
        for index in 0..<(stops.count - 1) {
            let lower = stops[index]
            let upper = stops[index + 1]
            if mbps <= upper {
                let seg = (mbps - lower) / (upper - lower)
                return (Double(index) + seg) / Double(stops.count - 1)
            }
        }
        return 1
    }

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let height = proxy.size.height
            let radius = min(width * 0.37, height * 0.48)
            let center = CGPoint(x: width / 2, y: radius + 14)
            let currentAngleDeg = Self.startDeg + Self.sweepDeg * fraction

            ZStack {
                Canvas { context, _ in
                    // Background track arc
                    let trackPath = arcPath(center: center, radius: radius, startDeg: Self.startDeg, endDeg: Self.startDeg + Self.sweepDeg)
                    context.stroke(
                        trackPath,
                        with: .color(primaryColor.opacity(isDark ? 0.14 : 0.10)),
                        style: StrokeStyle(lineWidth: 11, lineCap: .round)
                    )

                    // Active glowing sweep arc
                    if fraction > 0.004 {
                        let activePath = arcPath(center: center, radius: radius, startDeg: Self.startDeg, endDeg: currentAngleDeg)
                        context.stroke(
                            activePath,
                            with: .color(accentColor),
                            style: StrokeStyle(lineWidth: 11, lineCap: .round)
                        )
                    }

                    // Tick marks & scale labels
                    for index in 0..<Self.stops.count {
                        let deg = Self.startDeg + (Self.sweepDeg * Double(index)) / Double(Self.stops.count - 1)
                        let p1 = polarPoint(center: center, radius: radius - 16, deg: deg)
                        let p2 = polarPoint(center: center, radius: radius - 9, deg: deg)
                        var tick = Path()
                        tick.move(to: p1)
                        tick.addLine(to: p2)
                        context.stroke(
                            tick,
                            with: .color(secondaryColor.opacity(0.65)),
                            style: StrokeStyle(lineWidth: 1.8, lineCap: .round)
                        )

                        let labelPt = polarPoint(center: center, radius: radius - 28, deg: deg)
                        let text = Text(Self.stopLabels[index])
                            .font(.system(size: 10, weight: .medium, design: .rounded))
                            .foregroundColor(secondaryColor.opacity(0.85))
                        context.draw(text, at: labelPt, anchor: .center)
                    }

                    // Needle
                    let tip = polarPoint(center: center, radius: radius - 24, deg: currentAngleDeg)
                    var needle = Path()
                    needle.move(to: center)
                    needle.addLine(to: tip)
                    context.stroke(
                        needle,
                        with: .color(accentColor),
                        style: StrokeStyle(lineWidth: 3.5, lineCap: .round)
                    )

                    // Center hub
                    let hubRect = CGRect(x: center.x - 6.5, y: center.y - 6.5, width: 13, height: 13)
                    context.fill(Path(ellipseIn: hubRect), with: .color(primaryColor))
                    context.stroke(Path(ellipseIn: hubRect), with: .color(accentColor), lineWidth: 2.5)
                }

                // Bottom-centered numeric readout
                VStack(spacing: 2) {
                    Spacer()
                    Text(String(format: "%.1f", max(0, value)))
                        .font(.system(size: 34, weight: .heavy, design: .rounded))
                        .foregroundStyle(primaryColor)
                        .contentTransition(.numericText())
                    Text(unit)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(secondaryColor)
                }
                .padding(.bottom, 2)
            }
        }
    }

    private func polarPoint(center: CGPoint, radius: CGFloat, deg: Double) -> CGPoint {
        let rad = deg * .pi / 180
        return CGPoint(
            x: center.x + radius * CGFloat(cos(rad)),
            y: center.y + radius * CGFloat(sin(rad))
        )
    }

    private func arcPath(center: CGPoint, radius: CGFloat, startDeg: Double, endDeg: Double) -> Path {
        var path = Path()
        path.addArc(
            center: center,
            radius: radius,
            startAngle: .degrees(startDeg),
            endAngle: .degrees(endDeg),
            clockwise: false
        )
        return path
    }
}

// MARK: - Activity Readiness & Grade Helpers

extension SpeedTestGrade {
    var tintColor: Color {
        switch self {
        case .aPlus, .a: return .green
        case .b: return .cyan
        case .c: return .orange
        case .d: return .red
        }
    }
}

private enum SpeedTestActivity: String, CaseIterable, Identifiable {
    case streaming
    case gaming
    case videoCalls
    case cloud

    var id: String { rawValue }

    var shortTitle: String {
        switch self {
        case .streaming: "4K HDR"
        case .gaming: "Gaming"
        case .videoCalls: "Calls"
        case .cloud: "Cloud"
        }
    }

    var symbol: String {
        switch self {
        case .streaming: "tv.fill"
        case .gaming: "gamecontroller.fill"
        case .videoCalls: "video.fill"
        case .cloud: "icloud.and.arrow.up.fill"
        }
    }

    func explanation(for tier: ActivityStrengthTier, record: SpeedTestRecord) -> String {
        switch self {
        case .streaming:
            return "\(tier.title) for 4K HDR streaming (\(String(format: "%.1f", record.downMbps)) Mbps down)."
        case .gaming:
            return "\(tier.title) for online gaming (\(Int(record.pingMs.rounded())) ms ping, \(String(format: "%.1f", record.jitterMs)) ms jitter)."
        case .videoCalls:
            return "\(tier.title) for HD video calls (\(String(format: "%.1f", record.upMbps)) Mbps up, \(Int(record.pingMs.rounded())) ms ping)."
        case .cloud:
            return "\(tier.title) for large cloud uploads and backups (\(String(format: "%.1f", record.upMbps)) Mbps up)."
        }
    }
}

private enum ActivityStrengthTier: Int {
    case poor = 1
    case fair = 2
    case good = 3
    case great = 4

    var title: String {
        switch self {
        case .great: "Great"
        case .good: "Good"
        case .fair: "Fair"
        case .poor: "Poor"
        }
    }

    var color: Color {
        switch self {
        case .great: .green
        case .good: .cyan
        case .fair: .orange
        case .poor: .red
        }
    }

    static func rating(for activity: SpeedTestActivity, record: SpeedTestRecord) -> ActivityStrengthTier {
        let ping = record.pingMs
        let jitter = record.jitterMs
        let down = record.downMbps
        let up = record.upMbps

        switch activity {
        case .gaming:
            if ping <= 20 && jitter <= 5 && down >= 15 && up >= 5 { return .great }
            if ping <= 45 && jitter <= 12 && down >= 10 && up >= 3 { return .good }
            if ping <= 80 && jitter <= 25 && down >= 5 && up >= 1 { return .fair }
            return .poor
        case .streaming:
            if down >= 50 { return .great }
            if down >= 25 { return .good }
            if down >= 10 { return .fair }
            return .poor
        case .videoCalls:
            if up >= 15 && down >= 15 && ping <= 40 && jitter <= 10 { return .great }
            if up >= 5 && down >= 8 && ping <= 75 && jitter <= 20 { return .good }
            if up >= 2 && down >= 3 && ping <= 120 { return .fair }
            return .poor
        case .cloud:
            if up >= 40 && down >= 40 { return .great }
            if up >= 15 && down >= 20 { return .good }
            if up >= 5 { return .fair }
            return .poor
        }
    }
}
