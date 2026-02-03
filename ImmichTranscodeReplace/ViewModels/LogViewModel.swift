import SwiftUI
import Combine
import os

@MainActor
final class LogViewModel: ObservableObject {
    @Published var entries: [LogEntry] = []
    @Published var filteredEntries: [LogEntry] = []
    @Published var activeFilters: Set<LogLevel> = Set(LogLevel.allCases)
    @Published var searchText: String = ""
    @Published var autoScroll: Bool = true

    private var cancellables = Set<AnyCancellable>()

    init() {
        setupSearch()
    }

    private func setupSearch() {
        $searchText
            .debounce(for: .milliseconds(300), scheduler: RunLoop.main)
            .sink { [weak self] _ in
                self?.applyFilters()
            }
            .store(in: &cancellables)
    }

    func addEntry(_ entry: LogEntry) {
        entries.append(entry)

        // Limit entries to prevent memory issues
        if entries.count > 10000 {
            entries.removeFirst(1000)
        }

        applyFilters()
    }

    func toggleFilter(_ level: LogLevel) {
        if activeFilters.contains(level) {
            activeFilters.remove(level)
        } else {
            activeFilters.insert(level)
        }
        applyFilters()
    }

    func clearLogs() {
        entries.removeAll()
        filteredEntries.removeAll()
    }

    private func applyFilters() {
        filteredEntries = entries.filter { entry in
            // Check level filter
            guard activeFilters.contains(entry.level) else { return false }

            // Check search text
            if !searchText.isEmpty {
                return entry.message.localizedCaseInsensitiveContains(searchText)
            }

            return true
        }
    }

    func exportLogs() -> String {
        var output = "Immich Transcode Replace - Log Export\n"
        output += "Exported: \(FormatHelpers.formatDate(Date()))\n"
        output += "Entries: \(entries.count)\n"
        output += String(repeating: "=", count: 60) + "\n\n"

        for entry in entries {
            let timestamp = FormatHelpers.formatTime(entry.timestamp)
            let level = entry.level.rawValue.uppercased().padding(toLength: 7, withPad: " ", startingAt: 0)
            output += "[\(timestamp)] \(level) \(entry.message)\n"
        }

        return output
    }

    func saveLogsToFile() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "immich-transcode-\(FormatHelpers.formatSessionID()).log"
        panel.allowedContentTypes = [.plainText]

        panel.begin { response in
            if response == .OK, let url = panel.url {
                do {
                    try self.exportLogs().write(to: url, atomically: true, encoding: .utf8)
                } catch {
                    print("Failed to save logs: \(error)")
                }
            }
        }
    }
}
