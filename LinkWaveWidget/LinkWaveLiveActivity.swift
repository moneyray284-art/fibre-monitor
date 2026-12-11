import ActivityKit
import SwiftUI
import WidgetKit

@available(iOSApplicationExtension 16.1, *)
struct LinkWaveLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: LinkWaveActivityAttributes.self) { context in
            VStack(alignment: .leading, spacing: 8) {
                Text(context.attributes.routerName).font(.headline)
                HStack { Text("↓ " + rate(context.state.downloadRateBytesPerSec)); Spacer(); Text("↑ " + rate(context.state.uploadRateBytesPerSec)) }
                Text("Today " + context.state.todayTotalBytes.formatted(.byteCount(style: .file)))
                HStack { Text(context.state.rxPowerDbm.map { String(format: "Rx %.1f dBm", $0) } ?? "Rx —"); Spacer(); Text("\(context.state.onlineClientCount) devices") }.font(.caption)
                if context.state.isSpeedTestActive { Text(context.state.speedTestPhase ?? "Speed Test").font(.caption) }
            }
            .foregroundStyle(.white)
            .padding()
            .activityBackgroundTint(.black.opacity(0.85))
            .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: "wifi")
                        .foregroundStyle(signalColor(context.state.rxPowerDbm))
                        .accessibilityLabel("LinkWave")
                }
                DynamicIslandExpandedRegion(.trailing) {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(signalColor(context.state.rxPowerDbm))
                            .frame(width: 6, height: 6)
                        Text(context.state.rxPowerDbm.map { String(format: "%.1f dBm", $0) } ?? "Rx —")
                            .font(.caption2.monospacedDigit())
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(context.attributes.routerName)
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack(spacing: 8) {
                        Text("↓ " + rate(context.state.downloadRateBytesPerSec))
                        Spacer(minLength: 4)
                        Text("↑ " + rate(context.state.uploadRateBytesPerSec))
                        Spacer(minLength: 4)
                        Text(context.state.todayTotalBytes.formatted(.byteCount(style: .file)))
                        Spacer(minLength: 4)
                        Label("\(context.state.onlineClientCount)", systemImage: "person.2")
                    }
                    .font(.caption2.monospacedDigit())
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                }
            } compactLeading: {
                Image(systemName: "wifi")
                    .foregroundStyle(signalColor(context.state.rxPowerDbm))
            } compactTrailing: {
                Text("↓" + compactRate(context.state.downloadRateBytesPerSec))
                    .font(.caption2.monospacedDigit())
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            } minimal: {
                Image(systemName: "wifi")
                    .foregroundStyle(signalColor(context.state.rxPowerDbm))
            }
        }
    }

    private func rate(_ bytes: Double) -> String {
        guard bytes.isFinite, bytes >= 1 else { return "0 KB/s" }
        let clamped = min(bytes, 1e15)
        if clamped < 1_000 {
            return String(format: "%.1f KB/s", clamped / 1_000)
        }
        if clamped < 1_000_000 {
            return String(format: "%.0f KB/s", clamped / 1_000)
        }
        if clamped < 1_000_000_000 {
            return String(format: "%.1f MB/s", clamped / 1_000_000)
        }
        return String(format: "%.2f GB/s", clamped / 1_000_000_000)
    }

    private func compactRate(_ bytes: Double) -> String {
        guard bytes.isFinite, bytes >= 1 else { return "0K" }
        let clamped = min(bytes, 1e15)
        if clamped < 1_000 {
            return String(format: "%.1fK", clamped / 1_000)
        }
        if clamped < 1_000_000 {
            return String(format: "%.0fK", clamped / 1_000)
        }
        if clamped < 1_000_000_000 {
            return String(format: "%.1fM", clamped / 1_000_000)
        }
        return String(format: "%.1fG", clamped / 1_000_000_000)
    }

    private func signalColor(_ rx: Double?) -> Color {
        guard let rx else { return .gray }
        if rx <= -27 || rx > -8 { return .red }
        if rx < -24 { return .orange }
        return .green
    }
}
