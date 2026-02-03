import Foundation
import os

// MARK: - Safety Check Results

struct PreFlightCheckResult {
    var serverReachable: CheckResult = .pending
    var apiKeyValid: CheckResult = .pending
    var permissionsGranted: CheckResult = .pending
    var serverVersionOK: CheckResult = .pending
    var replaceEndpointExists: CheckResult = .pending
    var diskSpaceOK: CheckResult = .pending
    var noInterruptedSession: CheckResult = .pending

    var allCriticalPassed: Bool {
        serverReachable == .passed &&
        apiKeyValid == .passed &&
        permissionsGranted.isPassed
    }

    var hasWarnings: Bool {
        [serverVersionOK, replaceEndpointExists, diskSpaceOK, noInterruptedSession]
            .contains { $0 == .warning }
    }
}

enum CheckResult: Equatable {
    case pending
    case checking
    case passed
    case warning
    case failed(String)

    var isPassed: Bool {
        switch self {
        case .passed, .warning: return true
        default: return false
        }
    }

    var message: String? {
        if case .failed(let msg) = self { return msg }
        return nil
    }
}

// MARK: - Safety Checker

actor SafetyChecker {
    private let logger = Logger(subsystem: "com.immich-tools.transcode-replace", category: "SafetyChecker")

    // MARK: - Pre-Flight Checks

    func runPreFlightChecks(
        apiClient: ImmichAPIClient,
        stateManager: StateManager,
        config: AppConfig,
        estimatedBackupSize: Int64
    ) async -> PreFlightCheckResult {
        var result = PreFlightCheckResult()

        // Check 1: Server reachable
        logger.info("Pre-flight: Checking server connectivity...")
        do {
            let pong = try await apiClient.ping()
            result.serverReachable = pong ? .passed : .failed("Invalid ping response")
        } catch {
            result.serverReachable = .failed(error.localizedDescription)
            return result // Can't continue without server
        }

        // Check 2: API key valid
        logger.info("Pre-flight: Validating API key...")
        do {
            _ = try await apiClient.getServerVersion()
            result.apiKeyValid = .passed
        } catch ImmichAPIError.unauthorized {
            result.apiKeyValid = .failed("Invalid API key")
            return result
        } catch {
            result.apiKeyValid = .failed(error.localizedDescription)
            return result
        }

        // Check 3: Permissions
        logger.info("Pre-flight: Checking permissions...")
        do {
            let permissions = try await apiClient.validatePermissions()
            if permissions.allPermissionsGranted {
                result.permissionsGranted = .passed
            } else {
                result.permissionsGranted = .warning
            }
        } catch {
            result.permissionsGranted = .warning
        }

        // Check 4: Server version
        logger.info("Pre-flight: Checking server version...")
        do {
            let version = try await apiClient.getServerVersion()
            let minVersion = config.safety.minimumVersion
            if version >= minVersion {
                result.serverVersionOK = .passed
            } else {
                result.serverVersionOK = .warning
            }
        } catch {
            result.serverVersionOK = .warning
        }

        // Check 5: Replace endpoint exists (deprecated warning)
        result.replaceEndpointExists = .warning

        // Check 6: Disk space (if backup enabled)
        if config.backup.enabled {
            logger.info("Pre-flight: Checking disk space...")
            let diskChecker = DiskSpaceChecker()
            do {
                let spaceResult = try diskChecker.checkSpaceForBackups(
                    estimatedBackupSize: estimatedBackupSize,
                    backupDirectory: config.backup.directoryURL
                )
                result.diskSpaceOK = spaceResult.sufficient ? .passed : .warning
            } catch {
                result.diskSpaceOK = .warning
            }
        } else {
            result.diskSpaceOK = .passed
        }

        // Check 7: No interrupted session
        logger.info("Pre-flight: Checking for interrupted sessions...")
        let interruptedSessions = await stateManager.findInterruptedSessions()
        if interruptedSessions.isEmpty {
            result.noInterruptedSession = .passed
        } else {
            result.noInterruptedSession = .warning
        }

        logger.info("Pre-flight checks complete: \(result.allCriticalPassed ? "PASSED" : "FAILED")")
        return result
    }

    // MARK: - Motion Photo / Live Photo Detection

    func isMotionPhoto(_ asset: AssetInfo, livePhotoVideoIDs: Set<String>) -> Bool {
        // Rule 1: originalPath contains "encoded-video"
        if asset.originalPath.contains("encoded-video") {
            logger.debug("Asset \(asset.id) is motion photo: path contains 'encoded-video'")
            return true
        }

        // Rule 2: Asset is linked to a parent as a live photo video
        if asset.livePhotoVideoId != nil {
            logger.debug("Asset \(asset.id) is motion photo: has livePhotoVideoId")
            return true
        }

        // Rule 3: This asset IS a live photo video (reverse lookup)
        if livePhotoVideoIDs.contains(asset.id) {
            logger.debug("Asset \(asset.id) is motion photo: is a live photo video component")
            return true
        }

        return false
    }

    // MARK: - Per-Asset Safety Checks

    func validateAssetForProcessing(
        _ asset: AssetInfo,
        transcodeSize: Int64,
        config: AppConfig
    ) -> AssetValidationResult {
        // Check 1: Transcode exists and has size
        guard transcodeSize > 0 else {
            return .skip(reason: "Transcode has zero size")
        }

        // Check 2: Transcode is smaller than original (unless allowed)
        let originalSize = asset.originalSize
        if transcodeSize >= originalSize && !config.safety.allowTranscodeLargerThanOriginal {
            return .skip(reason: "Transcode (\(FormatHelpers.formatBytes(transcodeSize))) is not smaller than original (\(FormatHelpers.formatBytes(originalSize)))")
        }

        // Check 3: Asset is not trashed or offline
        if asset.isTrashed == true {
            return .skip(reason: "Asset is in trash")
        }

        if asset.isOffline == true {
            return .skip(reason: "Asset is offline")
        }

        return .proceed
    }

    func validatePostReplace(
        originalID: String,
        updatedAsset: AssetInfo
    ) -> PostReplaceValidationResult {
        // Critical: UUID must be unchanged
        guard updatedAsset.id == originalID else {
            return .failed(reason: "UUID changed from \(originalID) to \(updatedAsset.id)")
        }

        return .success
    }
}

// MARK: - Validation Results

enum AssetValidationResult {
    case proceed
    case skip(reason: String)
    case abort(reason: String)

    var canProceed: Bool {
        if case .proceed = self { return true }
        return false
    }
}

enum PostReplaceValidationResult {
    case success
    case failed(reason: String)

    var isSuccess: Bool {
        if case .success = self { return true }
        return false
    }
}
