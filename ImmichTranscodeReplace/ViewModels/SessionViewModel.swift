import SwiftUI
import Combine
import os

@MainActor
final class SessionViewModel: ObservableObject {
    // MARK: - Session State
    @Published var state: SessionEngineState = .idle
    @Published var stats: SessionStats = SessionStats()
    @Published var currentAsset: CurrentAssetInfo?

    // MARK: - Log Entries
    @Published var logEntries: [LogEntry] = []
    @Published var filteredLogEntries: [LogEntry] = []
    @Published var activeLogLevels: Set<LogLevel> = Set(LogLevel.allCases)

    // MARK: - Savings Data for Chart
    @Published var savingsData: [SavingsDataPoint] = []

    private var sessionEngine: SessionEngine?
    private var logTask: Task<Void, Never>?
    private let logger = Logger(subsystem: "com.immich-tools.transcode-replace", category: "SessionVM")

    // MARK: - Computed Properties

    var isProcessing: Bool {
        if case .processing = state { return true }
        return false
    }

    var isPaused: Bool {
        if case .paused = state { return true }
        return false
    }

    var isComplete: Bool {
        if case .completed = state { return true }
        return false
    }

    // MARK: - Engine Management

    func attachToEngine(_ engine: SessionEngine) {
        sessionEngine = engine
        startLogCollection(engine)
        subscribeToEngine(engine)
    }

    private func subscribeToEngine(_ engine: SessionEngine) {
        Task {
            for await newState in await engine.$state.values {
                self.state = newState
            }
        }

        Task {
            for await newStats in await engine.$stats.values {
                self.stats = newStats
                self.updateSavingsData(newStats)
            }
        }

        Task {
            for await asset in await engine.$currentAsset.values {
                self.currentAsset = asset
            }
        }
    }

    private func startLogCollection(_ engine: SessionEngine) {
        logTask?.cancel()
        logTask = Task {
            for await entry in engine.logStream {
                if !Task.isCancelled {
                    self.addLogEntry(entry)
                }
            }
        }
    }

    // MARK: - Log Management

    private func addLogEntry(_ entry: LogEntry) {
        logEntries.append(entry)

        // Keep log entries limited to prevent memory issues
        if logEntries.count > 10000 {
            logEntries.removeFirst(1000)
        }

        updateFilteredLogs()
    }

    func setLogFilter(_ levels: Set<LogLevel>) {
        activeLogLevels = levels
        updateFilteredLogs()
    }

    func toggleLogLevel(_ level: LogLevel) {
        if activeLogLevels.contains(level) {
            activeLogLevels.remove(level)
        } else {
            activeLogLevels.insert(level)
        }
        updateFilteredLogs()
    }

    private func updateFilteredLogs() {
        filteredLogEntries = logEntries.filter { activeLogLevels.contains($0.level) }
    }

    func clearLogs() {
        logEntries.removeAll()
        filteredLogEntries.removeAll()
    }

    func exportLogs() -> String {
        var output = "Immich Transcode Replace - Log Export\n"
        output += "Generated: \(FormatHelpers.formatDate(Date()))\n"
        output += String(repeating: "=", count: 60) + "\n\n"

        for entry in logEntries {
            let timestamp = FormatHelpers.formatTime(entry.timestamp)
            let level = entry.level.rawValue.uppercased().padding(toLength: 7, withPad: " ", startingAt: 0)
            output += "[\(timestamp)] \(level) \(entry.message)\n"
        }

        return output
    }

    // MARK: - Savings Chart Data

    private func updateSavingsData(_ stats: SessionStats) {
        let dataPoint = SavingsDataPoint(
            timestamp: Date(),
            cumulativeSavings: stats.bytesSaved,
            assetsProcessed: stats.processed
        )
        savingsData.append(dataPoint)

        // Keep data points limited
        if savingsData.count > 1000 {
            savingsData.removeFirst(100)
        }
    }
}

// MARK: - Chart Data Models

struct SavingsDataPoint: Identifiable {
    let id = UUID()
    let timestamp: Date
    let cumulativeSavings: Int64
    let assetsProcessed: Int

    var savingsGB: Double {
        Double(cumulativeSavings) / (1024 * 1024 * 1024)
    }
}
