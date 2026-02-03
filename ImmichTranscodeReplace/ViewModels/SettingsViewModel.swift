import SwiftUI
import os

@MainActor
final class SettingsViewModel: ObservableObject {
    @Published var config: AppConfig

    private let logger = Logger(subsystem: "com.immich-tools.transcode-replace", category: "SettingsVM")

    init() {
        self.config = AppConfig.load()
    }

    func reload() {
        self.config = AppConfig.load()
    }

    func save() {
        do {
            try config.save()
            logger.info("Configuration saved")
        } catch {
            logger.error("Failed to save configuration: \(error.localizedDescription)")
        }
    }

    func resetToDefaults() {
        config = AppConfig()
        save()
    }

    // MARK: - Filter Settings

    var useDateRange: Bool {
        get { config.filters.useDateRange }
        set { config.filters.useDateRange = newValue; save() }
    }

    var dateFrom: Date {
        get { config.filters.dateFrom ?? Calendar.current.date(byAdding: .year, value: -1, to: Date())! }
        set { config.filters.dateFrom = newValue; save() }
    }

    var dateTo: Date {
        get { config.filters.dateTo ?? Date() }
        set { config.filters.dateTo = newValue; save() }
    }

    var minimumSavingsMB: Int {
        get { config.filters.minimumSavingsMB }
        set { config.filters.minimumSavingsMB = newValue; save() }
    }

    var minimumSavingsPercent: Int {
        get { config.filters.minimumSavingsPercent }
        set { config.filters.minimumSavingsPercent = newValue; save() }
    }

    var maximumOriginalGB: Int {
        get { config.filters.maximumOriginalGB }
        set { config.filters.maximumOriginalGB = newValue; save() }
    }

    // MARK: - Backup Settings

    var backupEnabled: Bool {
        get { config.backup.enabled }
        set { config.backup.enabled = newValue; save() }
    }

    var backupDirectory: String {
        get { config.backup.directory }
        set { config.backup.directory = newValue; save() }
    }

    var maxBackupSizeGB: Int {
        get { config.backup.maxSizeGB }
        set { config.backup.maxSizeGB = newValue; save() }
    }

    var autoDeleteBackups: Bool {
        get { config.backup.autoDeleteAfterVerification }
        set { config.backup.autoDeleteAfterVerification = newValue; save() }
    }

    // MARK: - Performance Settings

    var concurrentWorkers: Int {
        get { config.performance.concurrentWorkers }
        set { config.performance.concurrentWorkers = newValue; save() }
    }

    var apiRateLimit: Int {
        get { config.performance.apiRateLimit }
        set { config.performance.apiRateLimit = newValue; save() }
    }

    var retryAttempts: Int {
        get { config.performance.retryAttempts }
        set { config.performance.retryAttempts = newValue; save() }
    }

    var retryDelaySeconds: Int {
        get { config.performance.retryDelaySeconds }
        set { config.performance.retryDelaySeconds = newValue; save() }
    }

    var requestTimeoutSeconds: Int {
        get { config.performance.requestTimeoutSeconds }
        set { config.performance.requestTimeoutSeconds = newValue; save() }
    }

    // MARK: - Safety Settings

    var verifyAfterReplace: Bool {
        get { config.safety.verifyAfterReplace }
        set { config.safety.verifyAfterReplace = newValue; save() }
    }

    var pauseOnConsecutiveErrors: Int {
        get { config.safety.pauseOnConsecutiveErrors }
        set { config.safety.pauseOnConsecutiveErrors = newValue; save() }
    }

    var allowTranscodeLarger: Bool {
        get { config.safety.allowTranscodeLargerThanOriginal }
        set { config.safety.allowTranscodeLargerThanOriginal = newValue; save() }
    }

    // MARK: - Notification Settings

    var sendOnCompletion: Bool {
        get { config.notifications.sendOnCompletion }
        set { config.notifications.sendOnCompletion = newValue; save() }
    }

    var sendWebhook: Bool {
        get { config.notifications.sendWebhook }
        set { config.notifications.sendWebhook = newValue; save() }
    }

    var webhookURL: String {
        get { config.notifications.webhookURL }
        set { config.notifications.webhookURL = newValue; save() }
    }
}
