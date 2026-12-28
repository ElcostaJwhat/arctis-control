import AppKit
import SwiftUI

/// Lets the user pick the app language (or follow the system) and relaunches the app.
struct LanguagePicker: View {
    static let languages: [(code: String, name: String)] = [
        ("en", "English"),
        ("it", "Italiano"),
        ("de", "Deutsch"),
        ("fr", "Français"),
        ("es", "Español"),
    ]

    private var current: String? {
        (UserDefaults.standard.array(forKey: "AppleLanguages") as? [String]).flatMap { list in
            // only an override set by us counts; otherwise we follow the system
            UserDefaults.standard.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "")?["AppleLanguages"] != nil
                ? list.first : nil
        }
    }

    var body: some View {
        Picker("Language", selection: Binding(get: { current }, set: { choose($0) })) {
            Text("System language").tag(String?.none)
            Divider()
            ForEach(Self.languages, id: \.code) { Text(verbatim: $0.name).tag(String?.some($0.code)) }
        }
    }

    private func choose(_ code: String?) {
        guard code != current else { return }
        if let code {
            UserDefaults.standard.set([code], forKey: "AppleLanguages")
        } else {
            UserDefaults.standard.removeObject(forKey: "AppleLanguages")
        }
        UserDefaults.standard.synchronize()
        relaunch()
    }

    private func relaunch() {
        let config = NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: config) { _, _ in
            DispatchQueue.main.async { NSApp.terminate(nil) }
        }
    }
}
