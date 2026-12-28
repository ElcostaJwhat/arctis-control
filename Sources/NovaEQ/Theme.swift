import NovaCore
import SwiftUI

/// Shared look: rounded tiles on the panel's own material, like Control Center.
enum Theme {
    static let panelWidth: CGFloat = 340
    static let margin: CGFloat = 12
    static let spacing: CGFloat = 10

    static func batteryColor(_ percent: Int) -> Color {
        percent > BatteryAlert.threshold ? .green : percent > 13 ? .orange : .red
    }
}

/// Rounded tile. A plain fill, not another material: the panel behind is already translucent.
struct Tile<Content: View>: View {
    var padding: CGFloat = 12
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

/// Battery ring, like the Batteries widget
struct BatteryTile: View {
    let title: LocalizedStringKey
    let icon: String
    let percent: Int?
    var charging = false

    var body: some View {
        Tile {
            HStack(spacing: 11) {
                ZStack {
                    Circle().stroke(Color.primary.opacity(0.1), lineWidth: 4.5)
                    Circle()
                        .trim(from: 0, to: CGFloat(percent ?? 0) / 100)
                        .stroke(Theme.batteryColor(percent ?? 0), style: StrokeStyle(lineWidth: 4.5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .opacity((percent ?? 0) == 0 ? 0 : 1)
                    Image(systemName: icon).font(.system(size: 14, weight: .medium))
                }
                .frame(width: 40, height: 40)
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 3) {
                        Text(verbatim: percent.map { "\($0)%" } ?? "–")
                            .font(.system(size: 17, weight: .semibold, design: .rounded).monospacedDigit())
                        if charging {
                            Image(systemName: "bolt.fill").font(.system(size: 10)).foregroundStyle(.green)
                        }
                    }
                    Text(title).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
                }
                Spacer(minLength: 0)
            }
        }
        .accessibilityElement(children: .combine)
        .animation(.smooth, value: percent)
    }
}

/// Round toggle with its label underneath, like the AirPods listening modes
struct RoundModeButton: View {
    let title: LocalizedStringKey
    let icon: String
    let isOn: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(isOn ? Color.white : Color.primary)
                    .frame(width: 44, height: 44)
                    .background(isOn ? Color.accentColor : Color.primary.opacity(hovering ? 0.16 : 0.1), in: Circle())
                Text(title)
                    .font(.system(size: 11, weight: isOn ? .semibold : .regular))
                    .foregroundStyle(isOn ? Color.primary : Color.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.snappy(duration: 0.2), value: isOn)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// Round icon used for the header and toolbar actions
struct CircleIcon: View {
    let systemName: String
    @State private var hovering = false

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.secondary)
            .frame(width: 26, height: 26)
            .background(Color.primary.opacity(hovering ? 0.14 : 0.07), in: Circle())
            .contentShape(Circle())
            .onHover { hovering = $0 }
    }
}

/// Battery level over time (values 0…100)
struct HistoryChart: View {
    let values: [Double]

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            if values.count > 1 {
                let line = steps(values.enumerated().map {
                    CGPoint(x: w * CGFloat($0.offset) / CGFloat(values.count - 1),
                            y: h * (1 - CGFloat(min(max($0.element, 0), 100)) / 100))
                })
                closed(line, w, h).fill(LinearGradient(colors: [.green.opacity(0.3), .green.opacity(0)],
                                                       startPoint: .top, endPoint: .bottom))
                line.stroke(Color.green, style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
            } else {
                Text("No data yet").font(.system(size: 11)).foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private func closed(_ line: Path, _ w: CGFloat, _ h: CGFloat) -> Path {
        var area = line
        area.addLine(to: CGPoint(x: w, y: h))
        area.addLine(to: CGPoint(x: 0, y: h))
        return area
    }

    private func steps(_ pts: [CGPoint]) -> Path {
        Path { p in
            p.move(to: pts[0])
            for i in 1..<pts.count {
                p.addLine(to: CGPoint(x: pts[i].x, y: pts[i - 1].y))
                p.addLine(to: pts[i])
            }
        }
    }
}
