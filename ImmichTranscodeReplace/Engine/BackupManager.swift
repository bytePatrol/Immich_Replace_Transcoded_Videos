import Foundation
import os

actor BackupManager {
    private let fileManager = FileManager.default
    private let logger = Logger(subsystem: "com.immich-tools.transcode-replace", category: "BackupManager")

    // MARK: - Backup Operations

    func backupOriginal(
        assetID: String,
        sessionID: String,
        originalExtension: String,
        from apiClient: ImmichAPIClient,
        to baseDirectory: URL,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> URL {
        // Create session backup directory
        let sessionBackupDir = baseDirectory.appendingPathComponent(sessionID)
        if !fileManager.fileExists(atPath: sessionBackupDir.path) {
            try fileManager.createDirectory(at: sessionBackupDir, withIntermediateDirectories: true)
        }

        let backupURL = sessionBackupDir.appendingPathComponent("\(assetID).\(originalExtension)")

        logger.info("Backing up \(assetID) to \(backupURL.path)")

        try await apiClient.downloadOriginal(id: assetID, to: backupURL, progress: progress)

        return backupURL
    }

    func verifyBackup(at url: URL, expectedSize: Int64) throws -> Bool {
        guard fileManager.fileExists(atPath: url.path) else {
            throw BackupError.backupNotFound(url.path)
        }

        let attributes = try fileManager.attributesOfItem(atPath: url.path)
        guard let fileSize = attributes[.size] as? Int64 else {
            throw BackupError.cannotReadSize
        }

        if fileSize != expectedSize {
            logger.error("Backup size mismatch: expected \(expectedSize), got \(fileSize)")
            throw BackupError.sizeMismatch(expected: expectedSize, actual: fileSize)
        }

        logger.debug("Backup verified: \(url.lastPathComponent) (\(fileSize) bytes)")
        return true
    }

    func restoreFromBackup(
        assetID: String,
        backupURL: URL,
        via replacer: AssetReplacer,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws {
        guard fileManager.fileExists(atPath: backupURL.path) else {
            throw BackupError.backupNotFound(backupURL.path)
        }

        logger.info("Restoring \(assetID) from backup")

        // When restoring, we don't have the original date, so pass nil
        _ = try await replacer.replace(assetID: assetID, withFileAt: backupURL, originalDate: nil, progress: progress)

        logger.info("Restoration complete for \(assetID)")
    }

    // MARK: - Cleanup

    func cleanupSessionBackups(sessionID: String, baseDirectory: URL) throws -> Int64 {
        let sessionBackupDir = baseDirectory.appendingPathComponent(sessionID)

        guard fileManager.fileExists(atPath: sessionBackupDir.path) else {
            return 0
        }

        // Calculate size before deletion
        let size = try directorySize(at: sessionBackupDir)

        try fileManager.removeItem(at: sessionBackupDir)
        logger.info("Cleaned up backups for session \(sessionID): \(FormatHelpers.formatBytes(size))")

        return size
    }

    func cleanupVerifiedBackups(session: SessionState, baseDirectory: URL) throws -> Int64 {
        var totalFreed: Int64 = 0
        let sessionBackupDir = baseDirectory.appendingPathComponent(session.sessionID)

        for (assetID, assetState) in session.assets {
            if assetState.status == .succeeded && assetState.verified {
                if let backupPath = assetState.backupPath {
                    let backupURL = URL(fileURLWithPath: backupPath)
                    if fileManager.fileExists(atPath: backupURL.path) {
                        let attributes = try fileManager.attributesOfItem(atPath: backupURL.path)
                        let size = attributes[.size] as? Int64 ?? 0
                        try fileManager.removeItem(at: backupURL)
                        totalFreed += size
                        logger.debug("Deleted verified backup: \(assetID)")
                    }
                }
            }
        }

        // Remove directory if empty
        if let contents = try? fileManager.contentsOfDirectory(atPath: sessionBackupDir.path),
           contents.isEmpty {
            try? fileManager.removeItem(at: sessionBackupDir)
        }

        logger.info("Cleaned up verified backups: \(FormatHelpers.formatBytes(totalFreed))")
        return totalFreed
    }

    // MARK: - Manifest

    func saveManifest(session: SessionState, baseDirectory: URL) throws {
        let sessionBackupDir = baseDirectory.appendingPathComponent(session.sessionID)
        let manifestURL = sessionBackupDir.appendingPathComponent("manifest.json")

        let manifest = BackupManifest(
            sessionID: session.sessionID,
            createdAt: session.createdAt,
            serverURL: session.serverURL,
            assets: session.assets.mapValues { assetState in
                BackupManifest.AssetBackupInfo(
                    originalFileName: assetState.originalFileName,
                    originalSize: assetState.originalSize,
                    backupPath: assetState.backupPath
                )
            }
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601

        let data = try encoder.encode(manifest)
        try data.write(to: manifestURL, options: .atomic)
    }

    func loadManifest(sessionID: String, baseDirectory: URL) throws -> BackupManifest? {
        let manifestURL = baseDirectory
            .appendingPathComponent(sessionID)
            .appendingPathComponent("manifest.json")

        guard fileManager.fileExists(atPath: manifestURL.path) else {
            return nil
        }

        let data = try Data(contentsOf: manifestURL)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        return try decoder.decode(BackupManifest.self, from: data)
    }

    // MARK: - Disk Space

    func checkDiskSpace(required: Int64, at directory: URL) throws -> Bool {
        let checker = DiskSpaceChecker()
        return try checker.validateSpace(required: required, at: directory)
    }

    func backupDirectorySize(baseDirectory: URL) -> Int64 {
        do {
            return try directorySize(at: baseDirectory)
        } catch {
            return 0
        }
    }

    private func directorySize(at url: URL) throws -> Int64 {
        guard let enumerator = fileManager.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey]) else {
            return 0
        }

        var totalSize: Int64 = 0
        for case let fileURL as URL in enumerator {
            let values = try fileURL.resourceValues(forKeys: [.fileSizeKey])
            totalSize += Int64(values.fileSize ?? 0)
        }

        return totalSize
    }
}

// MARK: - Backup Errors

enum BackupError: LocalizedError {
    case backupNotFound(String)
    case sizeMismatch(expected: Int64, actual: Int64)
    case cannotReadSize
    case insufficientSpace

    var errorDescription: String? {
        switch self {
        case .backupNotFound(let path):
            return "Backup not found: \(path)"
        case .sizeMismatch(let expected, let actual):
            return "Backup size mismatch: expected \(FormatHelpers.formatBytes(expected)), got \(FormatHelpers.formatBytes(actual))"
        case .cannotReadSize:
            return "Cannot read backup file size"
        case .insufficientSpace:
            return "Insufficient disk space for backup"
        }
    }
}

// MARK: - Backup Manifest

struct BackupManifest: Codable {
    let sessionID: String
    let createdAt: Date
    let serverURL: String
    let assets: [String: AssetBackupInfo]

    struct AssetBackupInfo: Codable {
        let originalFileName: String
        let originalSize: Int64
        let backupPath: String?
    }
}
