import AppKit
import SwiftUI

/// Small volume indicator, since macOS does not show its own for the headset
@MainActor
enum VolumeHUD {
    private static var panel: NSPanel?
    private static var hideTask: Task<Void, Never>?

    static func show(percent: Int) {
        let panel = self.panel ?? makePanel()
        self.panel = panel
        panel.contentView = NSHostingView(rootView: HUDView(percent: percent))
        if let screen = NSScreen.main {
            panel.setFrameOrigin(NSPoint(x: screen.visibleFrame.midX - panel.frame.width / 2,
                                         y: screen.visibleFrame.maxY - panel.frame.height - 12))
        }
        panel.orderFrontRegardless()
        hideTask?.cancel()
        hideTask = Task {
            try? await Task.sleep(for: .seconds(1.2))
            guard !Task.isCancelled else { return }
            panel.orderOut(nil)
        }
    }

    private static func makePanel() -> NSPanel {
        let p = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 220, height: 44),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.level = .statusBar
        p.isOpaque = false
        p.backgroundColor = .clear
        p.ignoresMouseEvents = true
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        return p
    }

    private struct HUDView: View {
        let percent: Int
        var body: some View {
            HStack(spacing: 10) {
                Image(systemName: "headphones")
                ProgressView(value: Double(percent), total: 100)
                Text(verbatim: "\(percent)%").font(.system(size: 12).monospacedDigit()).frame(width: 38, alignment: .trailing)
            }
            .padding(.horizontal, 14)
            .frame(width: 220, height: 44)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
        }
    }
}
