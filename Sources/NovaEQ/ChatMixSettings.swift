import AppKit
import SwiftUI

/// ChatMix section of the Settings page: on/off and the list of apps treated as chat.
struct ChatMixSettings: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        Section("ChatMix") {
            if AppState.chatMixSupported {
                Toggle(isOn: Binding(get: { state.chatMixEnabled }, set: { state.setChatMixEnabled($0) })) {
                    Text("ChatMix")
                    Text("Press the volume dial on the base or the headset to switch it between volume and ChatMix, then turn it to balance game and chat apps")
                }
                .toggleStyle(.switch)
                if let error = state.chatMixError {
                    Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                }
                if state.chatMixEnabled {
                    LabeledContent {
                        addMenu
                    } label: {
                        Text("Chat apps")
                        Text("Every other app counts as game audio")
                    }
                    ForEach(installedChatApps, id: \.bundleID) { app in
                        ChatAppRow(app: app) { state.removeChatApp(app.bundleID) }
                    }
                }
            } else {
                Text("ChatMix needs macOS 14.2 or later.").foregroundStyle(.secondary)
            }
        }
    }

    /// Chat apps from the list that are installed on this Mac (the defaults include apps you may not have)
    private var installedChatApps: [AppInfo] {
        state.chatApps.compactMap(AppInfo.init(bundleID:))
    }

    private var addMenu: some View {
        Menu {
            let candidates = NSWorkspace.shared.runningApplications
                .filter { $0.activationPolicy == .regular }
                .compactMap { $0.bundleIdentifier }
                .filter { !state.chatApps.contains($0) && $0 != Bundle.main.bundleIdentifier }
                .compactMap(AppInfo.init(bundleID:))
                .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            if candidates.isEmpty {
                Text("Open the app first, then add it here")
            }
            ForEach(candidates, id: \.bundleID) { app in
                Button { state.addChatApp(app.bundleID) } label: { Text(verbatim: app.name) }
            }
        } label: {
            Label("Add", systemImage: "plus")
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
    }
}

struct AppInfo {
    let bundleID: String
    let name: String
    let icon: NSImage

    init?(bundleID: String) {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return nil }
        self.bundleID = bundleID
        name = FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
        icon = NSWorkspace.shared.icon(forFile: url.path)
    }
}

private struct ChatAppRow: View {
    let app: AppInfo
    let onRemove: () -> Void

    var body: some View {
        LabeledContent {
            Button(action: onRemove) { Image(systemName: "minus.circle.fill") }
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
                .help(Text("Remove"))
        } label: {
            HStack(spacing: 8) {
                Image(nsImage: app.icon).resizable().frame(width: 20, height: 20)
                Text(verbatim: app.name).lineLimit(1)
            }
        }
    }
}
