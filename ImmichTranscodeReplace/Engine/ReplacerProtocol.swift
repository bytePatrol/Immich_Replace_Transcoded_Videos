import Foundation

// MARK: - Asset Replacer Protocol

protocol AssetReplacer {
    func replace(
        assetID: String,
        withFileAt fileURL: URL,
        originalDate: Date?,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> ReplaceResult

    var endpointDescription: String { get }
    var isDeprecated: Bool { get }
}

// MARK: - App-Level Errors

enum AppError: LocalizedError {
    case backupSizeMismatch(expected: Int64, got: Int64)
    case uuidChanged(expected: String, got: String)
    case verificationFailed(String)
    case assetNotFound(String)
    case transcodeNotFound(String)
    case unexpectedError(String)
    case sessionNotFound(String)
    case operationCancelled

    var errorDescription: String? {
        switch self {
        case .backupSizeMismatch(let expected, let got):
            return "Backup size mismatch: expected \(FormatHelpers.formatBytes(expected)), got \(FormatHelpers.formatBytes(got))"
        case .uuidChanged(let expected, let got):
            return "Asset UUID changed unexpectedly: was \(expected), now \(got)"
        case .verificationFailed(let reason):
            return "Verification failed: \(reason)"
        case .assetNotFound(let id):
            return "Asset not found: \(id)"
        case .transcodeNotFound(let id):
            return "Transcode not found for asset: \(id)"
        case .unexpectedError(let message):
            return "Unexpected error: \(message)"
        case .sessionNotFound(let id):
            return "Session not found: \(id)"
        case .operationCancelled:
            return "Operation was cancelled"
        }
    }
}
