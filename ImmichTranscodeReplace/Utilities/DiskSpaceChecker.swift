import Foundation
import os

enum DiskSpaceError: LocalizedError {
    case insufficientSpace(available: Int64, required: Int64)
    case cannotDetermineSpace

    var errorDescription: String? {
        switch self {
        case .insufficientSpace(let available, let required):
            return "Insufficient disk space. Available: \(FormatHelpers.formatBytes(available)), Required: \(FormatHelpers.formatBytes(required))"
        case .cannotDetermineSpace:
            return "Cannot determine available disk space"
        }
    }
}

final class DiskSpaceChecker {
    private let logger = Logger(subsystem: "com.immich-tools.transcode-replace", category: "DiskSpace")

    // MARK: - Available Space

    func availableSpace(at url: URL) throws -> Int64 {
        let values = try url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        if let capacity = values.volumeAvailableCapacityForImportantUsage {
            return capacity
        }

        // Fallback to regular available capacity
        let fallbackValues = try url.resourceValues(forKeys: [.volumeAvailableCapacityKey])
        if let capacity = fallbackValues.volumeAvailableCapacity {
            return Int64(capacity)
        }

        throw DiskSpaceError.cannotDetermineSpace
    }

    func availableSpaceForBackups(backupDirectory: URL) throws -> Int64 {
        // Ensure directory exists
        if !FileManager.default.fileExists(atPath: backupDirectory.path) {
            try FileManager.default.createDirectory(at: backupDirectory, withIntermediateDirectories: true)
        }
        return try availableSpace(at: backupDirectory)
    }

    // MARK: - Space Validation

    func validateSpace(required: Int64, at url: URL, buffer: Double = 0.1) throws -> Bool {
        let available = try availableSpace(at: url)
        let requiredWithBuffer = Int64(Double(required) * (1 + buffer))

        if available < requiredWithBuffer {
            logger.warning("Insufficient space: available=\(available), required=\(requiredWithBuffer)")
            throw DiskSpaceError.insufficientSpace(available: available, required: requiredWithBuffer)
        }

        return true
    }

    func checkSpaceForBackups(estimatedBackupSize: Int64, backupDirectory: URL) throws -> SpaceCheckResult {
        let available = try availableSpaceForBackups(backupDirectory: backupDirectory)
        let requiredWithBuffer = Int64(Double(estimatedBackupSize) * 1.1) // 10% buffer

        if available >= requiredWithBuffer {
            return SpaceCheckResult(
                available: available,
                required: estimatedBackupSize,
                sufficient: true,
                message: nil
            )
        } else {
            return SpaceCheckResult(
                available: available,
                required: estimatedBackupSize,
                sufficient: false,
                message: "Not enough space for backups. Available: \(FormatHelpers.formatBytes(available)), Required: \(FormatHelpers.formatBytes(requiredWithBuffer))"
            )
        }
    }

    // MARK: - Directory Size

    func directorySize(at url: URL) throws -> Int64 {
        let fileManager = FileManager.default
        guard let enumerator = fileManager.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey], options: [.skipsHiddenFiles]) else {
            return 0
        }

        var totalSize: Int64 = 0
        for case let fileURL as URL in enumerator {
            let values = try fileURL.resourceValues(forKeys: [.fileSizeKey])
            if let size = values.fileSize {
                totalSize += Int64(size)
            }
        }

        return totalSize
    }

    func backupDirectorySize(backupDirectory: URL) -> Int64 {
        do {
            return try directorySize(at: backupDirectory)
        } catch {
            logger.error("Failed to calculate backup directory size: \(error.localizedDescription)")
            return 0
        }
    }
}

struct SpaceCheckResult {
    let available: Int64
    let required: Int64
    let sufficient: Bool
    let message: String?

    var availableFormatted: String {
        FormatHelpers.formatBytes(available)
    }

    var requiredFormatted: String {
        FormatHelpers.formatBytes(required)
    }
}
