import Foundation
import UserNotifications
import os

@MainActor
final class NotificationManager: ObservableObject {
    @Published var isAuthorized: Bool = false

    private let center = UNUserNotificationCenter.current()
    private let logger = Logger(subsystem: "com.immich-tools.transcode-replace", category: "Notifications")

    init() {
        Task {
            await checkAuthorization()
        }
    }

    // MARK: - Authorization

    func requestPermission() async -> Bool {
        do {
            let granted = try await center.requestAuthorization(options: [.alert, .sound, .badge])
            await MainActor.run {
                isAuthorized = granted
            }
            logger.info("Notification permission: \(granted ? "granted" : "denied")")
            return granted
        } catch {
            logger.error("Failed to request notification permission: \(error.localizedDescription)")
            return false
        }
    }

    private func checkAuthorization() async {
        let settings = await center.notificationSettings()
        await MainActor.run {
            isAuthorized = settings.authorizationStatus == .authorized
        }
    }

    // MARK: - Notifications

    func sendCompletion(stats: SessionStats) {
        guard isAuthorized else { return }

        let content = UNMutableNotificationContent()
        content.title = "Processing Complete"
        content.body = "Processed \(stats.processed) videos, saved \(FormatHelpers.formatBytes(stats.bytesSaved))"
        content.sound = .default

        scheduleNotification(content: content, identifier: "completion-\(UUID().uuidString)")
    }

    func sendError(message: String) {
        guard isAuthorized else { return }

        let content = UNMutableNotificationContent()
        content.title = "Processing Error"
        content.body = message
        content.sound = .default

        scheduleNotification(content: content, identifier: "error-\(UUID().uuidString)")
    }

    func sendPaused(reason: String) {
        guard isAuthorized else { return }

        let content = UNMutableNotificationContent()
        content.title = "Processing Paused"
        content.body = reason
        content.sound = .default

        scheduleNotification(content: content, identifier: "paused-\(UUID().uuidString)")
    }

    func sendDiskSpaceWarning(available: Int64, required: Int64) {
        guard isAuthorized else { return }

        let content = UNMutableNotificationContent()
        content.title = "Low Disk Space"
        content.body = "Available: \(FormatHelpers.formatBytes(available)), Required: \(FormatHelpers.formatBytes(required))"
        content.sound = .default

        scheduleNotification(content: content, identifier: "disk-warning-\(UUID().uuidString)")
    }

    private func scheduleNotification(content: UNMutableNotificationContent, identifier: String) {
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)

        center.add(request) { [weak self] error in
            if let error = error {
                self?.logger.error("Failed to schedule notification: \(error.localizedDescription)")
            }
        }
    }

    // MARK: - Webhook

    func sendWebhook(url: String, stats: SessionStats) async throws {
        guard let webhookURL = URL(string: url) else {
            throw URLError(.badURL)
        }

        var request = URLRequest(url: webhookURL)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let payload: [String: Any] = [
            "event": "processing_complete",
            "stats": [
                "processed": stats.processed,
                "succeeded": stats.succeeded,
                "failed": stats.failed,
                "skipped": stats.skipped,
                "bytes_saved": stats.bytesSaved,
                "elapsed_seconds": stats.elapsedSeconds
            ]
        ]

        request.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let (_, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse,
              200...299 ~= httpResponse.statusCode else {
            throw URLError(.badServerResponse)
        }

        logger.info("Webhook sent successfully")
    }
}
