import SwiftUI

@main
struct ImmichTranscodeReplaceApp: App {
    @StateObject private var appState = AppState()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(appState)
                .frame(minWidth: 900, minHeight: 600)
        }
        .windowStyle(.automatic)
        .defaultSize(width: 1200, height: 800)
        .commands {
            CommandGroup(replacing: .newItem) { }

            CommandMenu("Session") {
                Button("Start Processing") {
                    NotificationCenter.default.post(name: .startProcessing, object: nil)
                }
                .keyboardShortcut("r", modifiers: [.command])
                .disabled(!appState.canStartProcessing)

                Button("Pause") {
                    NotificationCenter.default.post(name: .pauseProcessing, object: nil)
                }
                .keyboardShortcut("p", modifiers: [.command])
                .disabled(!appState.isProcessing)

                Button("Resume") {
                    NotificationCenter.default.post(name: .resumeProcessing, object: nil)
                }
                .keyboardShortcut("r", modifiers: [.command, .shift])
                .disabled(!appState.isPaused)

                Divider()

                Button("Stop") {
                    NotificationCenter.default.post(name: .stopProcessing, object: nil)
                }
                .keyboardShortcut(".", modifiers: [.command])
                .disabled(!appState.isProcessing && !appState.isPaused)

                Divider()

                Button("Dry Run") {
                    NotificationCenter.default.post(name: .dryRun, object: nil)
                }
                .keyboardShortcut("d", modifiers: [.command])
                .disabled(!appState.canStartProcessing)
            }

            CommandGroup(replacing: .help) {
                Button("Immich Transcode Replace Help") {
                    if let url = URL(string: "https://github.com/ryansheppard/immich-transcode-replace") {
                        NSWorkspace.shared.open(url)
                    }
                }

                Divider()

                Button("View on GitHub") {
                    if let url = URL(string: "https://github.com/ryansheppard/immich-transcode-replace") {
                        NSWorkspace.shared.open(url)
                    }
                }
            }
        }

        Settings {
            SettingsView()
                .environmentObject(appState)
        }
    }
}

extension Notification.Name {
    static let startProcessing = Notification.Name("startProcessing")
    static let pauseProcessing = Notification.Name("pauseProcessing")
    static let resumeProcessing = Notification.Name("resumeProcessing")
    static let stopProcessing = Notification.Name("stopProcessing")
    static let dryRun = Notification.Name("dryRun")
}
