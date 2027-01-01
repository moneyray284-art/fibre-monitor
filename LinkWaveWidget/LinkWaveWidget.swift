import SwiftUI
import WidgetKit

private struct LinkWaveEntry: TimelineEntry {
    let date: Date
    let snapshot: RouterSnapshot?
}

private struct LinkWaveProvider: TimelineProvider {
    func placeholder(in context: Context) -> LinkWaveEntry { LinkWaveEntry(date: Date(), snapshot: nil) }
    func getSnapshot(in context: Context, completion: @escaping (LinkWaveEntry) -> Void) {
        completion(LinkWaveEntry(date: Date(), snapshot: RouterSnapshotCacheForWidget.load()))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<LinkWaveEntry>) -> Void) {
        completion(Timeline(entries: [LinkWaveEntry(date: Date(), snapshot: RouterSnapshotCacheForWidget.load())],
                           policy: .after(Date().addingTimeInterval(15 * 60))))
    }
}

private enum RouterSnapshotCacheForWidget {
    static func load() -> RouterSnapshot? {
        let group = AppGroupResolver.resolve()
        if let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?.appendingPathComponent("router-snapshot.json"),
           let data = try? Data(contentsOf: url), let value = try? JSONDecoder().decode(RouterSnapshot.self, from: data) { return value }
        if let data = UserDefaults(suiteName: group)?.data(forKey: "linkwave.router.snapshot.v1") { return try? JSONDecoder().decode(RouterSnapshot.self, from: data) }
        return nil
    }
}

@main
struct LinkWaveWidgetBundle: WidgetBundle {
    var body: some Widget {
        LinkWaveUsageWidget()
        if #available(iOSApplicationExtension 16.1, *) { LinkWaveLiveActivity() }
    }
}

struct LinkWaveUsageWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "LinkWaveUsageWidget", provider: LinkWaveProvider()) { entry in
            UsageWidgetView(entry: entry)
        }
        .configurationDisplayName("LinkWave Usage")
        .description("Router signal and usage at a glance.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge])
    }
}

private struct UsageWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: LinkWaveEntry
    var body: some View {
        Group {
            if let snapshot = entry.snapshot {
                switch family {
                case .systemSmall: small(snapshot)
                case .systemMedium: medium(snapshot)
                case .systemExtraLarge: extraLarge(snapshot)
                default: large(snapshot)
                }
            } else { VStack(spacing: 6) { Image(systemName: "wifi"); Text("Open LinkWave to sync router").multilineTextAlignment(.center) } }
        }
        .font(.system(.caption, design: .rounded))
        .widgetBackground()
    }

    private func isSameDay(_ date: Date) -> Bool {
        date > .distantPast && Calendar.current.isDate(date, inSameDayAs: entry.date)
    }

    private func isSameMonth(_ date: Date) -> Bool {
        date > .distantPast && Calendar.current.isDate(date, equalTo: entry.date, toGranularity: .month)
    }

    private func todayUsage(_ s: RouterSnapshot) -> (total: UInt64, down: UInt64, up: UInt64) {
        isSameDay(s.updatedAt) ? (s.todayTotalBytes, s.todayDownloadBytes, s.todayUploadBytes) : (0, 0, 0)
    }

    @ViewBuilder
    private func updatedLabel(_ date: Date) -> some View {
        if date > .distantPast {
            Text(date, style: .relative)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        } else {
            Text("—")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }

    private func small(_ s: RouterSnapshot) -> some View {
        let today = todayUsage(s)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(s.routerName ?? "LinkWave")
                    .font(.headline)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 4)
                rxBadge(s)
            }
            Spacer(minLength: 0)
            Text("TODAY").font(.caption2).foregroundStyle(.secondary)
            Text(today.total.formatted(.byteCount(style: .file)))
                .font(.system(size: 26, weight: .bold, design: .rounded))
                .minimumScaleFactor(0.65)
                .lineLimit(1)
            HStack(spacing: 4) {
                Text("↓ " + today.down.formatted(.byteCount(style: .file)))
                    .lineLimit(1)
                    .minimumScaleFactor(0.68)
                Spacer(minLength: 2)
                Text("↑ " + today.up.formatted(.byteCount(style: .file)))
                    .lineLimit(1)
                    .minimumScaleFactor(0.68)
            }
            .font(.caption2)
            updatedLabel(s.updatedAt)
        }
    }

    private func medium(_ s: RouterSnapshot) -> some View {
        let today = todayUsage(s)
        return HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text(s.routerName ?? "LinkWave").font(.headline).lineLimit(1)
                Text("Today's usage").foregroundStyle(.secondary).lineLimit(1)
                Text(today.total.formatted(.byteCount(style: .file)))
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .minimumScaleFactor(0.65)
                    .lineLimit(1)
                Text("↓ " + today.down.formatted(.byteCount(style: .file)) + "  ↑ " + today.up.formatted(.byteCount(style: .file)))
                    .font(.caption2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.68)
                updatedLabel(s.updatedAt)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .leading, spacing: 9) {
                rxBadge(s)
                Label("\(s.onlineClientCount) devices online", systemImage: "person.2")
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                if let up = s.pppoeUptimeSeconds {
                    Label("WAN " + uptime(up), systemImage: "network")
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                if let model = s.routerModel ?? s.routerHost {
                    Text(model).lineLimit(1).foregroundStyle(.secondary)
                }
            }
            .font(.caption)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func large(_ s: RouterSnapshot) -> some View {
        let today = todayUsage(s)
        let sameMonth = isSameMonth(s.updatedAt)
        let monthTotal = sameMonth ? s.monthTotalBytes : 0
        let dailyAvg = sameMonth ? s.dailyAverageBytes : nil
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(s.routerName ?? "LinkWave").font(.headline).lineLimit(1)
                    Text(s.routerModel ?? s.routerHost ?? "Router").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 2) {
                    Label("\(s.onlineClientCount)", systemImage: "person.2")
                        .font(.caption)
                        .fixedSize()
                    updatedLabel(s.updatedAt)
                }
            }
            Divider()
            HStack {
                usageCard("Today", bytes: today.total, detail: "↓ " + today.down.formatted(.byteCount(style: .file)) + "  ↑ " + today.up.formatted(.byteCount(style: .file)))
                usageCard("This month", bytes: monthTotal, detail: dailyAvg.map { "Avg " + $0.formatted(.byteCount(style: .file)) + "/day" } ?? "Usage")
            }
            Divider()
            HStack {
                rxBadge(s)
                Spacer()
                if let up = s.pppoeUptimeSeconds {
                    Label("WAN " + uptime(up), systemImage: "network")
                        .font(.caption)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
        }
    }

    private func extraLarge(_ s: RouterSnapshot) -> some View {
        let today = todayUsage(s)
        let sameMonth = isSameMonth(s.updatedAt)
        let monthTotal = sameMonth ? s.monthTotalBytes : 0
        let dailyAvg = sameMonth ? s.dailyAverageBytes : nil
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(s.routerName ?? "LinkWave").font(.title3.weight(.bold)).lineLimit(1)
                    Text(s.routerModel ?? s.routerHost ?? "Router").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 8)
                rxBadge(s)
                Label("\(s.onlineClientCount) online", systemImage: "person.2")
                    .font(.caption)
                    .fixedSize()
                if let up = s.pppoeUptimeSeconds {
                    Label("WAN " + uptime(up), systemImage: "network")
                        .font(.caption)
                        .fixedSize()
                }
                updatedLabel(s.updatedAt)
            }
            Divider()
            HStack(spacing: 16) {
                usageCard(
                    "Today",
                    bytes: today.total,
                    detail: "↓ " + today.down.formatted(.byteCount(style: .file)) + "  ↑ " + today.up.formatted(.byteCount(style: .file))
                )
                Divider()
                usageCard(
                    "This month",
                    bytes: monthTotal,
                    detail: dailyAvg.map { "Avg " + $0.formatted(.byteCount(style: .file)) + "/day" } ?? "Usage"
                )
                Divider()
                VStack(alignment: .leading, spacing: 6) {
                    Text("Devices").font(.caption).foregroundStyle(.secondary)
                    Text("\(s.onlineClientCount) online")
                        .font(.system(size: 21, weight: .bold, design: .rounded))
                        .minimumScaleFactor(0.65)
                        .lineLimit(1)
                    Text(s.offlineClientCount.map { "\($0) offline" } ?? "Connected devices")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Spacer(minLength: 0)
        }
    }
    private func usageCard(_ title: String, bytes: UInt64, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 4) { Text(title).font(.caption).foregroundStyle(.secondary); Text(bytes.formatted(.byteCount(style: .file))).font(.system(size: 21, weight: .bold, design: .rounded)).minimumScaleFactor(0.65).lineLimit(1); Text(detail).font(.caption2).lineLimit(1).minimumScaleFactor(0.65) }.frame(maxWidth: .infinity, alignment: .leading)
    }
    private func rxBadge(_ s: RouterSnapshot) -> some View {
        HStack(spacing: 4) {
            Circle().fill(signalColor(s.rxPowerDbm)).frame(width: 7, height: 7)
            Text(s.rxPowerDbm.map { String(format: "%.1f dBm", $0) } ?? "Rx —").lineLimit(1)
        }
        .fixedSize()
    }
    private func signalColor(_ rx: Double?) -> Color {
        guard let rx else { return .gray }
        if rx <= -27 || rx > -8 { return .red }
        if rx < -24 { return .orange }
        return .green
    }
    private func uptime(_ seconds: Int) -> String {
        let clamped = max(0, seconds)
        let days = clamped / 86400
        let hours = (clamped % 86400) / 3600
        let minutes = (clamped % 3600) / 60
        if days > 0 { return "\(days)d \(hours)h" }
        if hours > 0 { return "\(hours)h \(minutes)m" }
        return "\(minutes)m"
    }
}

private extension View {
    @ViewBuilder func widgetBackground() -> some View {
        if #available(iOS 17.0, *) {
            containerBackground(for: .widget) { Color(.systemBackground) }
        } else {
            padding().background(Color(.systemBackground))
        }
    }
}
