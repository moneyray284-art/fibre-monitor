import SwiftUI

struct AppIconPickerTile: View {
    let choice: AppIconChoice
    let isSelected: Bool
    let logoColor: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 7) {
                LinkWaveAppIconPreview(choice: choice, logoColor: logoColor)
                    .frame(width: 66, height: 66)

                Text(choice.title)
                    .font(.caption.weight(isSelected ? .semibold : .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)

                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(isSelected ? logoColor : .secondary.opacity(0.55))
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 9)
            .background(
                isSelected ? logoColor.opacity(0.09) : Color.clear,
                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(isSelected ? logoColor.opacity(0.45) : Color.primary.opacity(0.08), lineWidth: 1)
            }
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(choice.title) app icon\(isSelected ? ", selected" : "")")
    }
}

struct LinkWaveAppIconPreview: View {
    let choice: AppIconChoice
    let logoColor: Color

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(backgroundGradient)

            RadialGradient(
                colors: [glowColor.opacity(0.28), .clear],
                center: .center,
                startRadius: 2,
                endRadius: 34
            )

            artwork
                .padding(11)
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.white.opacity(0.22), lineWidth: 0.8)
        }
        .shadow(color: .black.opacity(0.17), radius: 5, y: 3)
    }

    private var glowColor: Color {
        choice == .classic ? Color(red: 0.13, green: 0.83, blue: 0.93) : logoColor
    }

    private var backgroundGradient: LinearGradient {
        let colors: [Color] = choice == .classic
            ? [Color(red: 0.07, green: 0.20, blue: 0.36), Color(red: 0.025, green: 0.075, blue: 0.14)]
            : [Color(red: 0.055, green: 0.14, blue: 0.23), Color(red: 0.02, green: 0.045, blue: 0.08)]
        return LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    @ViewBuilder
    private var artwork: some View {
        switch choice {
        case .launchArcs:
            PrismWavePreviewMark(accent: logoColor)
        case .monogramI:
            OrbitalPulsePreviewMark(accent: logoColor)
        case .arcsI:
            FibreBoltPreviewMark(accent: logoColor)
        case .linkRing:
            FibrePrismPreviewMark(accent: logoColor)
        case .wavefrontW:
            InfinityLinkPreviewMark(accent: logoColor)
        case .classic, .orange, .blue, .purple, .green:
            ClassicWiFiPreviewMark()
        }
    }
}

private struct ClassicWiFiPreviewMark: View {
    private let cyan = Color(red: 0.13, green: 0.83, blue: 0.93)
    private let soft = Color(red: 0.40, green: 0.91, blue: 0.98)

    var body: some View {
        GeometryReader { geometry in
            let center = CGPoint(x: geometry.size.width / 2, y: geometry.size.height * 0.78)
            let startAngle = Angle.degrees(224)
            let endAngle = Angle.degrees(316)
            let startRadians = CGFloat(startAngle.radians)
            ZStack {
                Path { path in
                    for fraction in [0.56, 0.38, 0.21] {
                        let radius = geometry.size.width * fraction
                        path.move(to: CGPoint(
                            x: center.x + cos(startRadians) * radius,
                            y: center.y + sin(startRadians) * radius
                        ))
                        path.addArc(
                            center: center,
                            radius: radius,
                            startAngle: startAngle,
                            endAngle: endAngle,
                            clockwise: false
                        )
                    }
                }
                .stroke(
                    LinearGradient(colors: [soft, cyan], startPoint: .top, endPoint: .bottom),
                    style: StrokeStyle(lineWidth: 3.4, lineCap: .round, lineJoin: .round)
                )

                Circle()
                    .fill(soft)
                    .frame(width: 6.5, height: 6.5)
                    .position(center)
            }
        }
    }
}

private struct PrismWavePreviewMark: View {
    let accent: Color

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack {
                wavePath(w: w, h: h, yOffset: -h * 0.14)
                    .stroke(accent.opacity(0.32), style: StrokeStyle(lineWidth: 2.0, lineCap: .round))
                wavePath(w: w, h: h, yOffset: h * 0.14)
                    .stroke(accent.opacity(0.55), style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
                wavePath(w: w, h: h, yOffset: 0)
                    .stroke(accent, style: StrokeStyle(lineWidth: 4.4, lineCap: .round))
                Circle()
                    .fill(.white.opacity(0.92))
                    .frame(width: 4.5, height: 4.5)
                    .position(x: w * 0.92, y: h * 0.36)
            }
        }
    }

    private func wavePath(w: CGFloat, h: CGFloat, yOffset: CGFloat) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: w * 0.08, y: h * 0.62 + yOffset))
        path.addCurve(
            to: CGPoint(x: w * 0.50, y: h * 0.50 + yOffset),
            control1: CGPoint(x: w * 0.24, y: h * 0.32 + yOffset),
            control2: CGPoint(x: w * 0.39, y: h * 0.32 + yOffset)
        )
        path.addCurve(
            to: CGPoint(x: w * 0.92, y: h * 0.36 + yOffset),
            control1: CGPoint(x: w * 0.61, y: h * 0.68 + yOffset),
            control2: CGPoint(x: w * 0.76, y: h * 0.68 + yOffset)
        )
        return path
    }
}

private struct OrbitalPulsePreviewMark: View {
    let accent: Color

    var body: some View {
        ZStack {
            Circle()
                .stroke(accent.opacity(0.24), lineWidth: 2.0)
            Circle()
                .trim(from: 0.75, to: 0.94)
                .stroke(accent, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
            Circle()
                .stroke(accent.opacity(0.48), lineWidth: 2.4)
                .padding(7)
            Circle()
                .trim(from: 0.50, to: 0.75)
                .stroke(accent, style: StrokeStyle(lineWidth: 2.8, lineCap: .round))
                .padding(7)
            Circle()
                .fill(accent.opacity(0.24))
                .frame(width: 17, height: 17)
            Circle()
                .fill(accent)
                .frame(width: 11, height: 11)
            Circle()
                .fill(.white.opacity(0.92))
                .frame(width: 4.5, height: 4.5)
        }
    }
}

private struct FibreBoltPreviewMark: View {
    let accent: Color

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let center = CGPoint(x: w / 2, y: h / 2)
            let arcRadius = min(w, h) * 0.44

            ZStack {
                Path { path in
                    path.addArc(center: center, radius: arcRadius, startAngle: .degrees(146), endAngle: .degrees(214), clockwise: false)
                    path.move(to: CGPoint(x: center.x + arcRadius * cos(-34 * .pi / 180), y: center.y + arcRadius * sin(-34 * .pi / 180)))
                    path.addArc(center: center, radius: arcRadius, startAngle: .degrees(-34), endAngle: .degrees(34), clockwise: false)
                }
                .stroke(accent.opacity(0.38), style: StrokeStyle(lineWidth: 2.4, lineCap: .round))

                Path { path in
                    path.move(to: CGPoint(x: w * 0.56, y: h * 0.08))
                    path.addLine(to: CGPoint(x: w * 0.25, y: h * 0.54))
                    path.addLine(to: CGPoint(x: w * 0.47, y: h * 0.54))
                    path.addLine(to: CGPoint(x: w * 0.42, y: h * 0.92))
                    path.addLine(to: CGPoint(x: w * 0.75, y: h * 0.46))
                    path.addLine(to: CGPoint(x: w * 0.53, y: h * 0.46))
                    path.closeSubpath()
                }
                .fill(accent)
            }
        }
    }
}

private struct FibrePrismPreviewMark: View {
    let accent: Color

    var body: some View {
        ZStack {
            HexagonShape()
                .fill(accent.opacity(0.14))
            HexagonShape()
                .stroke(accent, style: StrokeStyle(lineWidth: 2.6, lineJoin: .round))
            HexagonShape()
                .fill(accent.opacity(0.22))
                .padding(8)
            HexagonShape()
                .stroke(accent.opacity(0.85), style: StrokeStyle(lineWidth: 1.6, lineJoin: .round))
                .padding(8)
            Circle()
                .fill(accent)
                .frame(width: 11, height: 11)
            Circle()
                .fill(.white.opacity(0.92))
                .frame(width: 4.5, height: 4.5)
        }
    }
}

private struct HexagonShape: Shape {
    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2
        var path = Path()
        for idx in 0..<6 {
            let angle = CGFloat(-90 + idx * 60) * .pi / 180
            let pt = CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
            if idx == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
        }
        path.closeSubpath()
        return path
    }
}

private struct InfinityLinkPreviewMark: View {
    let accent: Color

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let scale = min(w, h) / 708.0
            let cy = h / 2
            let radius = 114.0 * scale
            let lineW = 64.0 * scale
            let gapW = 92.0 * scale
            let pillW = (148.0 + 2.0 * 114.0) * scale
            let pillH = 2.0 * radius
            let offsetX = 134.0 * scale
            let leftArcCenter = CGPoint(x: w / 2 - 60.0 * scale, y: cy)
            let rightArcCenter = CGPoint(x: w / 2 + 60.0 * scale, y: cy)

            ZStack {
                // Left link
                Capsule()
                    .stroke(accent, lineWidth: lineW)
                    .frame(width: pillW, height: pillH)
                    .position(x: w / 2 - offsetX, y: cy)

                // Knockout gap at bottom crossing (right link passes over left)
                Path { path in
                    path.addArc(
                        center: rightArcCenter,
                        radius: radius,
                        startAngle: .degrees(104),
                        endAngle: .degrees(146),
                        clockwise: false
                    )
                }
                .stroke(.black, style: StrokeStyle(lineWidth: gapW, lineCap: .butt))
                .blendMode(.destinationOut)

                // Right link (luminous soft tint of accent)
                Capsule()
                    .stroke(accent, lineWidth: lineW)
                    .frame(width: pillW, height: pillH)
                    .position(x: w / 2 + offsetX, y: cy)
                Capsule()
                    .stroke(Color.white.opacity(0.42), lineWidth: lineW)
                    .frame(width: pillW, height: pillH)
                    .position(x: w / 2 + offsetX, y: cy)

                // Knockout gap at top crossing (left link passes over right)
                Path { path in
                    path.addArc(
                        center: leftArcCenter,
                        radius: radius,
                        startAngle: .degrees(-78),
                        endAngle: .degrees(-34),
                        clockwise: false
                    )
                }
                .stroke(.black, style: StrokeStyle(lineWidth: gapW, lineCap: .butt))
                .blendMode(.destinationOut)

                // Left link top-right overpass
                Path { path in
                    path.addArc(
                        center: leftArcCenter,
                        radius: radius,
                        startAngle: .degrees(-90),
                        endAngle: .degrees(-14),
                        clockwise: false
                    )
                }
                .stroke(accent, style: StrokeStyle(lineWidth: lineW, lineCap: .round))
            }
            .compositingGroup()
        }
    }
}
