import Foundation

// MARK: - App Configuration

struct AppConfig: Codable {
    var filters: FilterSettings
    var backup: BackupSettings
    var performance: PerformanceSettings
    var safety: SafetySettings
    var notifications: NotificationSettings

    init() {
        self.filters = FilterSettings()
        self.backup = BackupSettings()
        self.performance = PerformanceSettings()
        self.safety = SafetySettings()
        self.notifications = NotificationSettings()
    }

    static func load() -> AppConfig {
        let fileManager = FileManager.default
        let configURL = AppConfig.configFileURL

        guard fileManager.fileExists(atPath: configURL.path),
              let data = try? Data(contentsOf: configURL),
              let config = try? JSONDecoder().decode(AppConfig.self, from: data) else {
            return AppConfig()
        }
        return config
    }

    func save() throws {
        let fileManager = FileManager.default
        let configURL = AppConfig.configFileURL
        let configDir = configURL.deletingLastPathComponent()

        if !fileManager.fileExists(atPath: configDir.path) {
            try fileManager.createDirectory(at: configDir, withIntermediateDirectories: true)
        }

        let encoder = JSONEncoder()
        encoder.outputFormatting = .prettyPrinted
        let data = try encoder.encode(self)
        try data.write(to: configURL, options: .atomic)
    }

    static var configFileURL: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return appSupport
            .appendingPathComponent("ImmichTranscodeReplace")
            .appendingPathComponent("config.json")
    }
}

// MARK: - Backup Settings

struct BackupSettings: Codable {
    var enabled: Bool = true
    var directory: String
    var maxSizeGB: Int = 500
    var autoDeleteAfterVerification: Bool = false

    init() {
        let home = FileManager.default.homeDirectoryForCurrentUser
        self.directory = home.appendingPathComponent("immich-transcode-backups").path
        self.enabled = true
        self.maxSizeGB = 500
        self.autoDeleteAfterVerification = false
    }

    var directoryURL: URL {
        URL(fileURLWithPath: directory)
    }

    var maxSizeBytes: Int64 {
        Int64(maxSizeGB) * 1024 * 1024 * 1024
    }
}

// MARK: - Performance Settings

struct PerformanceSettings: Codable {
    var concurrentWorkers: Int = 1
    var apiRateLimit: Int = 10
    var retryAttempts: Int = 3
    var retryDelaySeconds: Int = 5
    var requestTimeoutSeconds: Int = 120

    var retryDelay: TimeInterval {
        TimeInterval(retryDelaySeconds)
    }

    var requestTimeout: TimeInterval {
        TimeInterval(requestTimeoutSeconds)
    }
}

// MARK: - Safety Settings

struct SafetySettings: Codable {
    var verifyAfterReplace: Bool = true
    var skipMotionPhotos: Bool = true  // Always true, not configurable
    var pauseOnConsecutiveErrors: Int = 10
    var minimumServerVersion: String = "1.100.0"
    var allowTranscodeLargerThanOriginal: Bool = false

    var minimumVersion: ServerVersion {
        let parts = minimumServerVersion.split(separator: ".").compactMap { Int($0) }
        return ServerVersion(
            major: parts.count > 0 ? parts[0] : 1,
            minor: parts.count > 1 ? parts[1] : 100,
            patch: parts.count > 2 ? parts[2] : 0
        )
    }
}

// MARK: - Notification Settings

struct NotificationSettings: Codable {
    var sendOnCompletion: Bool = true
    var sendWebhook: Bool = false
    var webhookURL: String = ""
}

// MARK: - Processing Settings (Runtime)

struct ProcessingSettings {
    let backupEnabled: Bool
    let backupDirectory: URL
    let verifyAfterReplace: Bool
    let autoDeleteBackups: Bool
    let concurrentWorkers: Int
    let retryAttempts: Int
    let retryDelay: TimeInterval
    let dryRun: Bool

    init(from config: AppConfig, dryRun: Bool = false) {
        self.backupEnabled = config.backup.enabled
        self.backupDirectory = config.backup.directoryURL
        self.verifyAfterReplace = config.safety.verifyAfterReplace
        self.autoDeleteBackups = config.backup.autoDeleteAfterVerification
        self.concurrentWorkers = config.performance.concurrentWorkers
        self.retryAttempts = config.performance.retryAttempts
        self.retryDelay = config.performance.retryDelay
        self.dryRun = dryRun
    }
}
