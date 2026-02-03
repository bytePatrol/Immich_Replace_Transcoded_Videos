import Foundation
import os

// MARK: - ReplaceAsset Implementation (Deprecated Endpoint)

final class ReplaceAssetReplacer: AssetReplacer {
    private let apiClient: ImmichAPIClient
    private let logger = Logger(subsystem: "com.immich-tools.transcode-replace", category: "Replacer")

    var endpointDescription: String {
        "PUT /assets/{id}/original (replaceAsset)"
    }

    var isDeprecated: Bool {
        true
    }

    init(apiClient: ImmichAPIClient) {
        self.apiClient = apiClient
    }

    func replace(
        assetID: String,
        withFileAt fileURL: URL,
        originalDate: Date?,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> ReplaceResult {
        logger.info("Replacing asset \(assetID) with file \(fileURL.lastPathComponent)")

        // Note: The response ID is the TRASHED OLD asset, not the active one
        // The active asset keeps the UUID used in the API call URL
        let result = try await apiClient.replaceAsset(id: assetID, with: fileURL, originalDate: originalDate, progress: progress)

        logger.info("Replace complete for \(assetID): status=\(result.status)")

        // Verify the result
        guard result.status == "replaced" else {
            throw AppError.verificationFailed("Unexpected status: \(result.status)")
        }

        return result
    }
}
