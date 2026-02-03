import Foundation
import os

actor StateManager {
    private let fileManager = FileManager.default
    private let logger = Logger(subsystem: "com.immich-tools.transcode-replace", category: "StateManager")

    // MARK: - Directory Paths

    private var appSupportDir: URL {
        let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return appSupport.appendingPathComponent("ImmichTranscodeReplace")
    }

    private var sessionsDir: URL {
        appSupportDir.appendingPathComponent("sessions")
    }

    private var logsDir: URL {
        appSupportDir.appendingPathComponent("logs")
    }

    // MARK: - Initialization

    init() {
        Task {
            await ensureDirectoriesExist()
        }
    }

    private func ensureDirectoriesExist() {
        do {
            try fileManager.createDirectory(at: sessionsDir, withIntermediateDirectories: true)
            try fileManager.createDirectory(at: logsDir, withIntermediateDirectories: true)
        } catch {
            logger.error("Failed to create directories: \(error.localizedDescription)")
        }
    }

    // MARK: - Session State Management

    func createSession(serverURL: String, serverVersion: String) -> SessionState {
        let sessionID = FormatHelpers.formatSessionID()
        let session = SessionState(
            sessionID: sessionID,
            serverURL: serverURL,
            serverVersion: serverVersion
        )
        logger.info("Created session: \(sessionID)")
        return session
    }

    func saveSession(_ session: SessionState) async throws {
        let fileURL = sessionsDir.appendingPathComponent("\(session.sessionID).json")
        let tempURL = sessionsDir.appendingPathComponent("\(session.sessionID).tmp")

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601

        let data = try encoder.encode(session)

        // Write to temp file first
        try data.write(to: tempURL, options: .atomic)

        // Atomic rename
        if fileManager.fileExists(atPath: fileURL.path) {
            try fileManager.removeItem(at: fileURL)
        }
        try fileManager.moveItem(at: tempURL, to: fileURL)

        logger.debug("Session saved: \(session.sessionID)")
    }

    func loadSession(sessionID: String) async throws -> SessionState? {
        let fileURL = sessionsDir.appendingPathComponent("\(sessionID).json")

        guard fileManager.fileExists(atPath: fileURL.path) else {
            return nil
        }

        let data = try Data(contentsOf: fileURL)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        return try decoder.decode(SessionState.self, from: data)
    }

    func listSessions() async -> [SessionState] {
        do {
            let files = try fileManager.contentsOfDirectory(at: sessionsDir, includingPropertiesForKeys: [.creationDateKey])
            let jsonFiles = files.filter { $0.pathExtension == "json" }

            var sessions: [SessionState] = []
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601

            for file in jsonFiles {
                if let data = try? Data(contentsOf: file),
                   let session = try? decoder.decode(SessionState.self, from: data) {
                    sessions.append(session)
                }
            }

            // Sort by creation date, newest first
            return sessions.sorted { $0.createdAt > $1.createdAt }
        } catch {
            logger.error("Failed to list sessions: \(error.localizedDescription)")
            return []
        }
    }

    func findInterruptedSessions() async -> [SessionState] {
        let sessions = await listSessions()
        return sessions.filter { $0.status == .processing || $0.status == .paused }
    }

    func deleteSession(sessionID: String) async throws {
        let fileURL = sessionsDir.appendingPathComponent("\(sessionID).json")
        if fileManager.fileExists(atPath: fileURL.path) {
            try fileManager.removeItem(at: fileURL)
            logger.info("Deleted session: \(sessionID)")
        }
    }

    // MARK: - Log File Management

    func logFileURL(for sessionID: String) -> URL {
        logsDir.appendingPathComponent("\(sessionID).log")
    }

    func appendLog(_ entry: LogEntry, to sessionID: String) async {
        let fileURL = logFileURL(for: sessionID)

        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        let timestamp = formatter.string(from: entry.timestamp)

        let levelPrefix: String
        switch entry.level {
        case .debug: levelPrefix = "DEBUG"
        case .info: levelPrefix = "INFO"
        case .success: levelPrefix = "SUCCESS"
        case .warning: levelPrefix = "WARN"
        case .error: levelPrefix = "ERROR"
        }

        let line = "\(timestamp) [\(levelPrefix)] \(entry.message)\n"

        do {
            if !fileManager.fileExists(atPath: fileURL.path) {
                fileManager.createFile(atPath: fileURL.path, contents: nil)
            }

            let handle = try FileHandle(forWritingTo: fileURL)
            try handle.seekToEnd()
            if let data = line.data(using: .utf8) {
                try handle.write(contentsOf: data)
            }
            try handle.close()
        } catch {
            logger.error("Failed to append log: \(error.localizedDescription)")
        }
    }

    func readLogs(for sessionID: String) async -> [LogEntry] {
        let fileURL = logFileURL(for: sessionID)

        guard fileManager.fileExists(atPath: fileURL.path),
              let content = try? String(contentsOf: fileURL, encoding: .utf8) else {
            return []
        }

        // Parse log file back into LogEntry objects
        var entries: [LogEntry] = []
        let lines = content.components(separatedBy: "\n")

        for line in lines where !line.isEmpty {
            if let entry = parseLogLine(line) {
                entries.append(entry)
            }
        }

        return entries
    }

    private func parseLogLine(_ line: String) -> LogEntry? {
        // Format: "HH:mm:ss [LEVEL] message"
        let pattern = #"^(\d{2}:\d{2}:\d{2}) \[(\w+)\] (.+)$"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) else {
            return nil
        }

        guard let levelRange = Range(match.range(at: 2), in: line),
              let messageRange = Range(match.range(at: 3), in: line) else {
            return nil
        }

        let levelStr = String(line[levelRange])
        let message = String(line[messageRange])

        let level: LogLevel
        switch levelStr {
        case "DEBUG": level = .debug
        case "INFO": level = .info
        case "SUCCESS": level = .success
        case "WARN": level = .warning
        case "ERROR": level = .error
        default: level = .info
        }

        return LogEntry(level: level, message: message)
    }
}
