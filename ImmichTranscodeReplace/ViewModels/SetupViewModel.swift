import SwiftUI
import Combine
import os

@MainActor
final class SetupViewModel: ObservableObject {
    // MARK: - Input Fields
    @Published var serverURL: String = ""
    @Published var apiKey: String = ""
    @Published var storeInKeychain: Bool = true
    @Published var showAPIKey: Bool = false

    // MARK: - Connection Status
    @Published var isTestingConnection: Bool = false
    @Published var connectionChecks: [ConnectionCheck] = []
    @Published var isConnectionValid: Bool = false
    @Published var connectionError: String?

    // MARK: - Server Info
    @Published var serverVersion: ServerVersion?
    @Published var permissions: PermissionSet?

    private let logger = Logger(subsystem: "com.immich-tools.transcode-replace", category: "SetupVM")

    // MARK: - Initialization

    init() {
        loadSavedConnection()
    }

    private func loadSavedConnection() {
        // Load URL from UserDefaults
        if let savedURL = UserDefaults.standard.string(forKey: "serverURL") {
            serverURL = savedURL
            // Try to load API key from keychain
            if let savedKey = try? KeychainManager.loadAPIKey(for: savedURL) {
                apiKey = savedKey
            }
        }
    }

    // MARK: - Connection Testing

    func testConnection(using apiClient: ImmichAPIClient) async {
        guard !serverURL.isEmpty, !apiKey.isEmpty else {
            connectionError = "Please enter both server URL and API key"
            return
        }

        guard let baseURL = parseServerURL(serverURL) else {
            connectionError = "Invalid server URL format"
            return
        }

        isTestingConnection = true
        connectionError = nil
        connectionChecks = [
            ConnectionCheck(name: "Server reachable", status: .pending),
            ConnectionCheck(name: "API key valid", status: .pending),
            ConnectionCheck(name: "Permissions", status: .pending),
            ConnectionCheck(name: "Server version", status: .pending),
            ConnectionCheck(name: "Replace endpoint", status: .pending)
        ]
        isConnectionValid = false

        await apiClient.configure(baseURL: baseURL, apiKey: apiKey)

        // Check 1: Server reachable (ping)
        do {
            let pong = try await apiClient.ping()
            if pong {
                updateCheck(0, status: .success, detail: "Server responded")
            } else {
                updateCheck(0, status: .failed, detail: "Invalid ping response")
                isTestingConnection = false
                return
            }
        } catch {
            updateCheck(0, status: .failed, detail: error.localizedDescription)
            connectionError = "Cannot reach server: \(error.localizedDescription)"
            isTestingConnection = false
            return
        }

        // Check 2: API key valid
        do {
            let version = try await apiClient.getServerVersion()
            serverVersion = version
            updateCheck(1, status: .success, detail: "Authenticated")
        } catch ImmichAPIError.unauthorized {
            updateCheck(1, status: .failed, detail: "Invalid API key")
            connectionError = "Invalid API key"
            isTestingConnection = false
            return
        } catch {
            updateCheck(1, status: .failed, detail: error.localizedDescription)
            connectionError = "Authentication failed: \(error.localizedDescription)"
            isTestingConnection = false
            return
        }

        // Check 3: Permissions
        do {
            let perms = try await apiClient.validatePermissions()
            permissions = perms
            if perms.allPermissionsGranted {
                updateCheck(2, status: .success, detail: "read, replace, download")
            } else {
                updateCheck(2, status: .warning, detail: "Missing: \(perms.missingPermissions.joined(separator: ", "))")
            }
        } catch {
            updateCheck(2, status: .warning, detail: "Could not verify all permissions")
        }

        // Check 4: Server version
        if let version = serverVersion {
            let minVersion = ServerVersion(major: 1, minor: 100, patch: 0)
            if version >= minVersion {
                updateCheck(3, status: .success, detail: version.versionString)
            } else {
                updateCheck(3, status: .warning, detail: "\(version.versionString) (minimum: v1.100.0)")
            }
        } else {
            updateCheck(3, status: .warning, detail: "Could not determine version")
        }

        // Check 5: Replace endpoint (deprecated warning)
        updateCheck(4, status: .warning, detail: "replaceAsset is deprecated but functional")

        isConnectionValid = connectionChecks[0].status == .success &&
                           connectionChecks[1].status == .success
        isTestingConnection = false
    }

    private func updateCheck(_ index: Int, status: ConnectionCheckStatus, detail: String? = nil) {
        guard index < connectionChecks.count else { return }
        connectionChecks[index].status = status
        connectionChecks[index].detail = detail
    }

    // MARK: - URL Parsing

    private func parseServerURL(_ urlString: String) -> URL? {
        var cleanURL = urlString.trimmingCharacters(in: .whitespacesAndNewlines)

        // Add protocol if missing
        if !cleanURL.hasPrefix("http://") && !cleanURL.hasPrefix("https://") {
            cleanURL = "http://" + cleanURL
        }

        // Remove trailing slash
        while cleanURL.hasSuffix("/") {
            cleanURL.removeLast()
        }

        // Append /api if not present
        if !cleanURL.hasSuffix("/api") {
            cleanURL += "/api"
        }

        return URL(string: cleanURL)
    }

    // MARK: - Save Connection

    func saveConnection(appState: AppState) async {
        let cleanURL = serverURL.trimmingCharacters(in: .whitespacesAndNewlines)

        // Save URL to UserDefaults
        UserDefaults.standard.set(cleanURL, forKey: "serverURL")

        // Save API key to keychain if enabled
        if storeInKeychain {
            do {
                try KeychainManager.saveAPIKey(apiKey, for: cleanURL)
                logger.info("API key saved to keychain")
            } catch {
                logger.error("Failed to save API key: \(error.localizedDescription)")
            }
        }

        // Update app state
        appState.saveConnection(url: cleanURL)
        appState.setConnected(true, version: serverVersion)

        // Configure the shared API client
        if let baseURL = parseServerURL(cleanURL) {
            await appState.apiClient.configure(baseURL: baseURL, apiKey: apiKey)
        }
    }
}

// MARK: - Connection Check Model

struct ConnectionCheck: Identifiable {
    let id = UUID()
    var name: String
    var status: ConnectionCheckStatus
    var detail: String?
}

enum ConnectionCheckStatus {
    case pending
    case inProgress
    case success
    case warning
    case failed

    var icon: String {
        switch self {
        case .pending: return "circle"
        case .inProgress: return "arrow.2.circlepath"
        case .success: return "checkmark.circle.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .failed: return "xmark.circle.fill"
        }
    }

    var color: String {
        switch self {
        case .pending: return "TextTertiary"
        case .inProgress: return "Accent"
        case .success: return "Success"
        case .warning: return "Warning"
        case .failed: return "Danger"
        }
    }
}
