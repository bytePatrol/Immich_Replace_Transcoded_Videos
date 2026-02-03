import SwiftUI
import Combine
import os

@MainActor
final class DashboardViewModel: ObservableObject {
    // MARK: - UI State
    @Published var showStopConfirmation: Bool = false
    @Published var errorMessage: String?

    // MARK: - Settings (synced with AppConfig)
    @Published var backupEnabled: Bool = true {
        didSet {
            var config = AppConfig.load()
            config.backup.enabled = backupEnabled
            try? config.save()
        }
    }

    @Published var workerCount: Int = 1 {
        didSet {
            var config = AppConfig.load()
            config.performance.concurrentWorkers = workerCount
            try? config.save()
        }
    }

    func reloadConfig() {
        let config = AppConfig.load()
        backupEnabled = config.backup.enabled
        workerCount = config.performance.concurrentWorkers
    }

    private let logger = Logger(subsystem: "com.immich-tools.transcode-replace", category: "DashboardVM")

    // MARK: - Discovery

    func scan(using appState: AppState, filters: FilterSettings) {
        NSLog("[DashboardVM] Starting scan via AppState...")
        appState.startScan(filters: filters)
    }

    // MARK: - Processing

    func startProcessing(using appState: AppState, config: AppConfig, dryRun: Bool = false) async {
        guard let result = appState.discoveryResult else {
            NSLog("[DashboardVM] Cannot start: no discovery result")
            return
        }

        // Create session engine and register with AppState
        let engine = SessionEngine(apiClient: appState.apiClient, stateManager: appState.stateManager)
        appState.setActiveSessionEngine(engine)

        let settings = ProcessingSettings(from: config, dryRun: dryRun)

        await engine.startProcessing(
            candidates: result.eligible,
            settings: settings,
            serverURL: appState.serverURL,
            serverVersion: appState.serverVersion?.versionString ?? "unknown"
        )
    }

    func pause(appState: AppState) {
        Task {
            await appState.activeSessionEngine?.pause()
        }
    }

    func resume(appState: AppState) {
        Task {
            await appState.activeSessionEngine?.resume()
        }
    }

    func stop(appState: AppState) {
        Task {
            await appState.activeSessionEngine?.stop()
        }
    }
}
