import AppKit
import NovaCore
import SwiftUI

@main
struct NovaEQApp: App {
    @StateObject private var state = AppState.shared

    init() {
        // `--window` also shows the panel in a normal window (design work, screenshots)
        if CommandLine.arguments.contains("--window") {
            DispatchQueue.main.async { PreviewWindow.show() }
        }
    }

    var body: some Scene {
        MenuBarExtra {
            PanelView().environmentObject(state)
        } label: {
            MenuBarLabel(state: state, audio: state.audio)
        }
        .menuBarExtraStyle(.window)
    }
}

/// The menu bar item: headphones and the battery level, rendered to a template image
/// so macOS tints it like any other status item.
struct MenuBarLabel: View {
    @ObservedObject var state: AppState
    @ObservedObject var audio: HeadsetAudio

    var body: some View {
        Image(nsImage: render())
    }

    private func render() -> NSImage {
        let s = state.settings
        let battery = state.connected && s.headsetConnected == true ? s.headsetBattery : nil
        let renderer = ImageRenderer(content: MenuBarWidget(connected: state.connected, muted: audio.muted, battery: battery))
        renderer.scale = NSScreen.main?.backingScaleFactor ?? 2
        let image = renderer.nsImage ?? NSImage(systemSymbolName: "headphones", accessibilityDescription: nil)!
        image.isTemplate = true
        image.accessibilityDescription = "Arctis Control" + (battery.map { ", \($0)%" } ?? "")
        return image
    }
}

struct MenuBarWidget: View {
    let connected: Bool
    let muted: Bool
    let battery: Int?

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: muted ? "speaker.slash.circle.fill" : connected ? "headphones.circle.fill" : "headphones.circle")
                .font(.system(size: 15, weight: .medium))
            if let battery {
                Text(verbatim: "\(battery)%").font(.system(size: 12, weight: .medium).monospacedDigit())
            }
        }
        .foregroundStyle(.black)
        .frame(height: 18)
        .fixedSize()
    }
}

/// A plain window hosting the panel (only with `--window`).
@MainActor
enum PreviewWindow {
    private static var window: NSWindow?

    static func show() {
        let args = CommandLine.arguments
        let host = NSHostingView(rootView: PanelView(showingSettings: args.contains("--settings"))
            .environmentObject(AppState.shared))
        let w = NSWindow(contentRect: NSRect(origin: .zero, size: host.fittingSize),
                         styleMask: [.titled, .closable], backing: .buffered, defer: false)
        w.title = "Arctis Control"
        w.contentView = host
        w.isReleasedWhenClosed = false
        w.center()
        w.makeKeyAndOrderFront(nil)
        window = w
        NSApp.activate(ignoringOtherApps: true)
        // `--snapshot <file.png>` saves the window content and quits (design checks without screen recording)
        if let i = args.firstIndex(of: "--snapshot"), i + 1 < args.count {
            let path = args[i + 1]
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                w.setContentSize(host.fittingSize)
                host.layoutSubtreeIfNeeded()
                if let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
                    host.cacheDisplay(in: host.bounds, to: rep)
                    try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
                }
                NSApp.terminate(nil)
            }
        }
    }
}
