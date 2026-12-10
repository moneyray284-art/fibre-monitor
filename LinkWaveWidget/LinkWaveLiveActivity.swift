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
                DynamicIslandExpandedRegion(.leading) { Label("LinkWave", systemImage: "wifi").labelStyle(.iconOnly) }
                DynamicIslandExpandedRegion(.trailing) { Text("↓ " + rate(context.state.downloadRateBytesPerSec)).lineLimit(1).minimumScaleFactor(0.75) }
                DynamicIslandExpandedRegion(.center) { Text(context.attributes.routerName).font(.caption).lineLimit(1) }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack { Text("↓ " + rate(context.state.downloadRateBytesPerSec)); Spacer(); Text("↑ " + rate(context.state.uploadRateBytesPerSec)); Spacer(); Text(context.state.todayTotalBytes.formatted(.byteCount(style: .file))) }
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
            } compactLeading: { Image(systemName: "wifi") }
              compactTrailing: { Text("↓" + rate(context.state.downloadRateBytesPerSec)).lineLimit(1).minimumScaleFactor(0.7) }
              minimal: { Image(systemName: "wifi") }
        }
    }

    private func rate(_ bytes: Double) -> String {
        guard bytes.isFinite, bytes > 0 else { return "0 KB/s" }
        let clamped = min(bytes, 1e15)
        let safeBytes = Int64(clamped)
        return ByteCountFormatter.string(fromByteCount: safeBytes, countStyle: .file) + "/s"
    }
}
