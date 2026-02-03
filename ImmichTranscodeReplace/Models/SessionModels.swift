import Foundation

// MARK: - Session Engine State

enum SessionEngineState: Equatable {
    case idle
    case scanning
    case ready(DiscoveryResult)
    case processing
    case paused
    case stopping
    case completed(SessionResult)
    case error(String)

    static func == (lhs: SessionEngineState, rhs: SessionEngineState) -> Bool {
        switch (lhs, rhs) {
        case (.idle, .idle): return true
        case (.scanning, .scanning): return true
        case (.ready(let a), .ready(let b)): return a.eligible.count == b.eligible.count
        case (.processing, .processing): return true
        case (.paused, .paused): return true
        case (.stopping, .stopping): return true
        case (.completed(let a), .completed(let b)): return a.sessionID == b.sessionID
        case (.error(let a), .error(let b)): return a == b
        default: return false
        }
    }
}

// MARK: - Session State (Persisted)

struct SessionState: Codable {
    let sessionID: String
    let createdAt: Date
    var updatedAt: Date
    var status: SessionStatus
    let serverURL: String
    let serverVersion: String
    var stats: SessionStats
    var assets: [String: AssetState]

    init(sessionID: String = UUID().uuidString,
         serverURL: String,
         serverVersion: String) {
        self.sessionID = sessionID
        self.createdAt = Date()
        self.updatedAt = Date()
        self.status = .idle
        self.serverURL = serverURL
        self.serverVersion = serverVersion
        self.stats = SessionStats()
        self.assets = [:]
    }
}

enum SessionStatus: String, Codable {
    case idle
    case scanning
    case processing
    case paused
    case completed
    case failed
    case cancelled
}

// MARK: - Session Statistics

struct SessionStats: Codable {
    var totalEligible: Int = 0
    var processed: Int = 0
    var succeeded: Int = 0
    var failed: Int = 0
    var skipped: Int = 0
    var bytesSaved: Int64 = 0
    var bytesProcessed: Int64 = 0
    var totalOriginalBytes: Int64 = 0
    var totalTranscodeBytes: Int64 = 0
    var potentialSavings: Int64 = 0
    var startedAt: Date?
    var completedAt: Date?
    var elapsedSeconds: TimeInterval = 0

    var progressPercent: Double {
        guard totalEligible > 0 else { return 0 }
        return Double(processed) / Double(totalEligible) * 100
    }

    var assetsPerMinute: Double {
        guard elapsedSeconds > 60 else { return 0 }
        return Double(processed) / (elapsedSeconds / 60)
    }
}

// MARK: - Asset State (Per-Asset Progress)

struct AssetState: Codable, Identifiable {
    var id: String { assetID }
    let assetID: String
    var status: AssetStatus
    let originalFileName: String
    let originalPath: String
    let originalSize: Int64
    let originalMime: String
    let transcodeSize: Int64
    var backupPath: String?
    var replacedAt: Date?
    var verified: Bool = false
    var savingsBytes: Int64 = 0
    var error: String?
    var retryCount: Int = 0
    var lastAttempt: Date?

    var savingsPercent: Double {
        guard originalSize > 0 else { return 0 }
        return Double(savingsBytes) / Double(originalSize) * 100
    }
}

enum AssetStatus: String, Codable {
    case pending
    case inProgress
    case succeeded
    case failed
    case skipped
    case undone
}

// MARK: - Session Result

struct SessionResult: Codable {
    let sessionID: String
    let startedAt: Date
    let completedAt: Date
    let stats: SessionStats
    let status: SessionStatus

    var duration: TimeInterval {
        completedAt.timeIntervalSince(startedAt)
    }
}

// MARK: - Current Asset Info (For UI Display)

struct CurrentAssetInfo {
    let id: String
    let fileName: String
    let originalSize: Int64
    let transcodeSize: Int64
    var step: ProcessingStep
    var progress: Double
    var transferSpeed: Double?

    var savingsBytes: Int64 {
        originalSize - transcodeSize
    }

    var savingsPercent: Double {
        guard originalSize > 0 else { return 0 }
        return Double(savingsBytes) / Double(originalSize) * 100
    }
}

enum ProcessingStep: String {
    case verifying = "Verifying"
    case backingUp = "Backing up"
    case downloading = "Downloading"
    case uploading = "Uploading"
    case finalizing = "Finalizing"

    var description: String {
        rawValue
    }
}

// MARK: - Log Entry

struct LogEntry: Identifiable, Codable {
    let id: UUID
    let timestamp: Date
    let level: LogLevel
    let message: String
    let assetID: String?

    init(level: LogLevel, message: String, assetID: String? = nil) {
        self.id = UUID()
        self.timestamp = Date()
        self.level = level
        self.message = message
        self.assetID = assetID
    }
}

enum LogLevel: String, Codable, CaseIterable {
    case debug
    case info
    case success
    case warning
    case error

    var icon: String {
        switch self {
        case .debug: return "circle.fill"
        case .info: return "info.circle.fill"
        case .success: return "checkmark.circle.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .error: return "xmark.circle.fill"
        }
    }

    var colorName: String {
        switch self {
        case .debug: return "TextTertiary"
        case .info: return "Info"
        case .success: return "Success"
        case .warning: return "Warning"
        case .error: return "Danger"
        }
    }
}

// MARK: - Discovery Result

struct DiscoveryResult: Equatable {
    let eligible: [AssetCandidate]
    let skipped: [SkippedAsset]
    let motionPhotosSkipped: Int
    let belowThresholdSkipped: Int
    let alreadyProcessed: Int
    let totalOriginalBytes: Int64
    let totalTranscodeBytes: Int64
    let potentialSavings: Int64

    static func == (lhs: DiscoveryResult, rhs: DiscoveryResult) -> Bool {
        lhs.eligible.count == rhs.eligible.count &&
        lhs.potentialSavings == rhs.potentialSavings
    }

    var totalScanned: Int {
        eligible.count + skipped.count
    }
}

struct SkippedAsset: Identifiable, Equatable {
    let id: String
    let fileName: String
    let originalSize: Int64
    let transcodeSize: Int64
    let reason: SkipReason

    static func == (lhs: SkippedAsset, rhs: SkippedAsset) -> Bool {
        lhs.id == rhs.id
    }
}

enum SkipReason: Equatable {
    case noTranscode
    case belowSavingsThreshold(savings: Int64, minRequired: Int64)
    case belowPercentThreshold(percent: Double, minRequired: Int)
    case exceedsMaxSize(size: Int64, maxAllowed: Int64)
    case motionPhoto
    case alreadyProcessed
    case error(String)

    var displayText: String {
        switch self {
        case .noTranscode:
            return "No transcode available"
        case .belowSavingsThreshold(let savings, let minRequired):
            return "Savings \(FormatHelpers.formatBytes(savings)) below minimum \(FormatHelpers.formatBytes(minRequired))"
        case .belowPercentThreshold(let percent, let minRequired):
            return "Savings \(String(format: "%.1f%%", percent)) below minimum \(minRequired)%"
        case .exceedsMaxSize(let size, let maxAllowed):
            return "Original \(FormatHelpers.formatBytes(size)) exceeds max \(FormatHelpers.formatBytes(maxAllowed))"
        case .motionPhoto:
            return "Motion photo / Live photo"
        case .alreadyProcessed:
            return "Already processed"
        case .error(let msg):
            return "Error: \(msg)"
        }
    }
}

struct AssetCandidate: Identifiable, Equatable {
    let id: String
    let originalFileName: String
    let originalPath: String
    let originalMimeType: String
    let originalSize: Int64
    let transcodeSize: Int64
    let savings: Int64
    let savingsPercent: Double
    let duration: String?
    let createdAt: Date

    static func == (lhs: AssetCandidate, rhs: AssetCandidate) -> Bool {
        lhs.id == rhs.id
    }
}

// MARK: - Discovery Progress

struct DiscoveryProgress {
    let phase: DiscoveryPhase
    let currentPage: Int
    let totalPages: Int?
    let assetsScanned: Int
    let eligibleFound: Int
    let message: String
}

enum DiscoveryPhase {
    case starting
    case fetchingAssets
    case analyzingAssets
    case calculatingSizes
    case complete
}
