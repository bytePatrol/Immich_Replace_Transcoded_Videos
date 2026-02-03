import SwiftUI
import Combine
import os

@MainActor
final class AppState: ObservableObject {
    // MARK: - Navigation
    enum NavigationItem: Hashable {
        case setup
        case dashboard
        case logs
        case history
        case settings
    }

    @Published var selectedNavigation: NavigationItem = .setup
    @Published var isConnected: Bool = false

    // MARK: - Connection
    @Published var serverURL: String = ""
    @Published var serverVersion: ServerVersion?

    // MARK: - Session State
    @Published var sessionState: SessionEngineState = .idle
    @Published var isProcessing: Bool = false
    @Published var isPaused: Bool = false

    // MARK: - Scanning State (persists across tab switches)
    @Published var isScanning: Bool = false
    @Published var scanProgress: DiscoveryProgress?
    @Published var scanError: String?
    private var scanTask: Task<Void, Never>?

    // MARK: - Discovery Results
    @Published var discoveryResult: DiscoveryResult?

    // MARK: - Current Session Stats (persists across tab switches)
    @Published var sessionStats: SessionStats = SessionStats()
    @Published var currentAsset: CurrentAssetInfo?

    // MARK: - Shared Log View Model
    var logViewModel = LogViewModel()

    // MARK: - Active Session Engine (shared for log collection)
    var activeSessionEngine: SessionEngine?
    private var logCollectionTask: Task<Void, Never>?
    private var statsSubscriptionTask: Task<Void, Never>?
    private var stateSubscriptionTask: Task<Void, Never>?
    private var assetSubscriptionTask: Task<Void, Never>?

    // MARK: - Computed Properties
    var canStartProcessing: Bool {
        isConnected && discoveryResult != nil && !isProcessing && !isPaused
    }

    // MARK: - Shared Instances
    let apiClient: ImmichAPIClient
    let stateManager: StateManager
    let notificationManager: NotificationManager

    private let logger = Logger(subsystem: "com.immich-tools.transcode-replace", category: "AppState")

    init() {
        self.apiClient = ImmichAPIClient()
        self.stateManager = StateManager()
        self.notificationManager = NotificationManager()

        loadSavedConnection()
    }

    private func loadSavedConnection() {
        if let savedURL = UserDefaults.standard.string(forKey: "serverURL"), !savedURL.isEmpty {
            serverURL = savedURL
        }
    }

    func saveConnection(url: String) {
        serverURL = url
        UserDefaults.standard.set(url, forKey: "serverURL")
    }

    func setConnected(_ connected: Bool, version: ServerVersion? = nil) {
        isConnected = connected
        serverVersion = version
        if connected {
            selectedNavigation = .dashboard
        }
    }

    func updateSessionState(_ state: SessionEngineState) {
        sessionState = state
        switch state {
        case .idle:
            isProcessing = false
            isPaused = false
        case .scanning:
            isProcessing = false
            isPaused = false
        case .ready:
            isProcessing = false
            isPaused = false
        case .processing:
            isProcessing = true
            isPaused = false
        case .paused:
            isProcessing = false
            isPaused = true
        case .stopping:
            isProcessing = true
            isPaused = false
        case .completed:
            isProcessing = false
            isPaused = false
        case .error:
            isProcessing = false
            isPaused = false
        }
    }

    // MARK: - Scanning (persists across tab switches)

    func startScan(filters: FilterSettings) {
        // Cancel any existing scan
        scanTask?.cancel()

        // Reset state
        isScanning = true
        scanProgress = nil
        scanError = nil
        discoveryResult = nil

        logger.info("Starting scan with date range: \(filters.useDateRange)")

        // Create the scan task - this will persist even when switching tabs
        scanTask = Task { [weak self] in
            guard let self = self else { return }

            let engine = SessionEngine(apiClient: self.apiClient, stateManager: self.stateManager)

            do {
                let result = try await engine.scan(filters: filters) { progress in
                    // Update progress on main actor
                    await MainActor.run {
                        self.scanProgress = progress
                    }
                }

                await MainActor.run {
                    self.discoveryResult = result
                    self.isScanning = false
                    self.logger.info("Scan complete: \(result.eligible.count) eligible, \(result.skipped.count) skipped")
                }
            } catch is CancellationError {
                await MainActor.run {
                    self.isScanning = false
                    self.logger.info("Scan cancelled")
                }
            } catch {
                await MainActor.run {
                    self.scanError = error.localizedDescription
                    self.isScanning = false
                    self.logger.error("Scan failed: \(error.localizedDescription)")
                }
            }
        }
    }

    func cancelScan() {
        scanTask?.cancel()
        scanTask = nil
        isScanning = false
        scanProgress = nil
    }

    // MARK: - Session Engine Management

    func setActiveSessionEngine(_ engine: SessionEngine) {
        NSLog("[AppState] Setting active session engine")
        activeSessionEngine = engine
        startEngineSubscriptions(engine)
    }

    private func startEngineSubscriptions(_ engine: SessionEngine) {
        // Cancel existing subscriptions
        logCollectionTask?.cancel()
        statsSubscriptionTask?.cancel()
        stateSubscriptionTask?.cancel()
        assetSubscriptionTask?.cancel()

        NSLog("[AppState] Starting engine subscriptions")

        // Subscribe to logs
        logCollectionTask = Task { [weak self] in
            let stream = await engine.logStream
            for await entry in stream {
                guard let self = self, !Task.isCancelled else { break }
                await MainActor.run {
                    self.logViewModel.addEntry(entry)
                }
            }
        }

        // Subscribe to stats - persists across tab switches
        statsSubscriptionTask = Task { [weak self] in
            for await stats in await engine.$stats.values {
                guard let self = self, !Task.isCancelled else { break }
                await MainActor.run {
                    self.sessionStats = stats
                }
            }
        }

        // Subscribe to state
        stateSubscriptionTask = Task { [weak self] in
            for await state in await engine.$state.values {
                guard let self = self, !Task.isCancelled else { break }
                await MainActor.run {
                    self.updateSessionState(state)
                }
            }
        }

        // Subscribe to current asset
        assetSubscriptionTask = Task { [weak self] in
            for await asset in await engine.$currentAsset.values {
                guard let self = self, !Task.isCancelled else { break }
                await MainActor.run {
                    self.currentAsset = asset
                }
            }
        }
    }
}
