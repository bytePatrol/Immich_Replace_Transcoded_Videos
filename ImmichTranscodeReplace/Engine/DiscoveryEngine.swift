import Foundation
import os

// Debug logging helper
private func debugLog(_ message: String) {
    let path = NSHomeDirectory() + "/Desktop/immich_api_debug.log"
    let line = "[\(Date())] \(message)\n"
    if let data = line.data(using: .utf8) {
        if FileManager.default.fileExists(atPath: path) {
            if let handle = FileHandle(forWritingAtPath: path) {
                handle.seekToEndOfFile()
                handle.write(data)
                handle.closeFile()
            }
        } else {
            try? line.write(toFile: path, atomically: true, encoding: .utf8)
        }
    }
}

actor DiscoveryEngine {
    private let apiClient: ImmichAPIClient
    private let safetyChecker: SafetyChecker
    private let logger = Logger(subsystem: "com.immich-tools.transcode-replace", category: "Discovery")

    init(apiClient: ImmichAPIClient, safetyChecker: SafetyChecker) {
        self.apiClient = apiClient
        self.safetyChecker = safetyChecker
    }

    // MARK: - Discovery

    func discoverEligibleAssets(
        filters: FilterSettings,
        progress: @escaping (DiscoveryProgress) async -> Void
    ) async throws -> DiscoveryResult {
        debugLog("[Discovery] === STARTING FULL SCAN ===")
        debugLog("[Discovery] Date range enabled: \(filters.useDateRange), from: \(filters.dateFrom?.description ?? "nil"), to: \(filters.dateTo?.description ?? "nil")")
        NSLog("[Discovery] Starting asset discovery...")
        logger.info("Starting asset discovery...")

        await progress(DiscoveryProgress(
            phase: .starting,
            currentPage: 0,
            totalPages: nil,
            assetsScanned: 0,
            eligibleFound: 0,
            message: "Starting scan..."
        ))

        // Phase 1: Fetch all transcoded videos with pagination
        var allAssets: [AssetInfo] = []
        var page = 1
        let pageSize = 100
        var hasMorePages = true

        // Apply date filter at API level if enabled
        let dateFrom = filters.useDateRange ? filters.dateFrom : nil
        let dateTo = filters.useDateRange ? filters.dateTo : nil

        await progress(DiscoveryProgress(
            phase: .fetchingAssets,
            currentPage: page,
            totalPages: nil,
            assetsScanned: 0,
            eligibleFound: 0,
            message: "Fetching transcoded videos..."
        ))

        while hasMorePages {
            if Task.isCancelled { throw CancellationError() }

            NSLog("[Discovery] Fetching page %d...", page)
            logger.info("Fetching page \(page)...")
            let response: SearchResponse
            do {
                response = try await apiClient.searchTranscodedVideos(page: page, size: pageSize, dateFrom: dateFrom, dateTo: dateTo)
                NSLog("[Discovery] Page %d returned %d items, total: %d, nextPage: %@", page, response.assets.items.count, response.assets.totalCount, response.assets.nextPage ?? "nil")
                logger.info("Page \(page) returned \(response.assets.items.count) items")
            } catch {
                NSLog("[Discovery] ERROR fetching page %d: %@", page, error.localizedDescription)
                logger.error("Failed to fetch page \(page): \(error.localizedDescription)")
                throw error
            }

            allAssets.append(contentsOf: response.assets.items)

            // Check if there are more pages using the nextPage field
            hasMorePages = response.assets.nextPage != nil && !response.assets.items.isEmpty

            let totalAssets = response.assets.totalCount
            let totalPages = max(1, (totalAssets + pageSize - 1) / pageSize)
            await progress(DiscoveryProgress(
                phase: .fetchingAssets,
                currentPage: page,
                totalPages: totalPages,
                assetsScanned: allAssets.count,
                eligibleFound: 0,
                message: "Fetching page \(page) of \(totalPages)... (\(allAssets.count) videos)"
            ))

            page += 1
        }

        logger.info("Fetched \(allAssets.count) transcoded videos")
        debugLog("[Discovery] Fetched \(allAssets.count) total videos from API")

        // Phase 2: Build live photo video ID set for motion photo detection
        await progress(DiscoveryProgress(
            phase: .analyzingAssets,
            currentPage: 0,
            totalPages: nil,
            assetsScanned: allAssets.count,
            eligibleFound: 0,
            message: "Analyzing assets for motion photos..."
        ))

        var livePhotoVideoIDs = Set<String>()
        for asset in allAssets {
            if let livePhotoVideoId = asset.livePhotoVideoId {
                livePhotoVideoIDs.insert(livePhotoVideoId)
            }
        }
        logger.debug("Found \(livePhotoVideoIDs.count) live photo video IDs")

        // Phase 3: Filter and calculate sizes (PARALLEL PROCESSING)
        var eligible: [AssetCandidate] = []
        var skipped: [SkippedAsset] = []
        var motionPhotosSkipped = 0
        var belowThresholdSkipped = 0
        var totalOriginalBytes: Int64 = 0
        var totalTranscodeBytes: Int64 = 0

        // Process assets in parallel batches for much faster scanning
        let concurrentLimit = 50  // Number of concurrent API requests (increase if server can handle more)
        let totalCount = allAssets.count
        var processedCount = 0

        // Process in batches
        for batchStart in stride(from: 0, to: totalCount, by: concurrentLimit) {
            if Task.isCancelled { throw CancellationError() }

            let batchEnd = min(batchStart + concurrentLimit, totalCount)
            let batch = Array(allAssets[batchStart..<batchEnd])

            // Process batch in parallel using TaskGroup
            let batchResults = await withTaskGroup(of: AssetProcessingResult.self, returning: [AssetProcessingResult].self) { group in
                for asset in batch {
                    group.addTask {
                        await self.processAsset(asset, livePhotoVideoIDs: livePhotoVideoIDs, filters: filters)
                    }
                }

                var results: [AssetProcessingResult] = []
                for await result in group {
                    results.append(result)
                }
                return results
            }

            // Collect results from batch
            for result in batchResults {
                switch result {
                case .eligible(let candidate):
                    eligible.append(candidate)
                    totalOriginalBytes += candidate.originalSize
                    totalTranscodeBytes += candidate.transcodeSize
                case .skipped(let skippedAsset, let isMotionPhoto, let isBelowThreshold):
                    skipped.append(skippedAsset)
                    if isMotionPhoto { motionPhotosSkipped += 1 }
                    if isBelowThreshold { belowThresholdSkipped += 1 }
                }
            }

            processedCount += batch.count

            // Update progress after each batch
            await progress(DiscoveryProgress(
                phase: .calculatingSizes,
                currentPage: processedCount,
                totalPages: totalCount,
                assetsScanned: processedCount,
                eligibleFound: eligible.count,
                message: "Analyzing \(processedCount) of \(totalCount)... (\(eligible.count) eligible)"
            ))
        }

        let potentialSavings = totalOriginalBytes - totalTranscodeBytes
        debugLog("[Discovery] === SCAN COMPLETE ===")
        debugLog("[Discovery] Eligible: \(eligible.count), Skipped: \(skipped.count), Motion photos: \(motionPhotosSkipped), Below threshold: \(belowThresholdSkipped)")
        debugLog("[Discovery] Potential savings: \(potentialSavings) bytes")

        let result = DiscoveryResult(
            eligible: eligible,
            skipped: skipped,
            motionPhotosSkipped: motionPhotosSkipped,
            belowThresholdSkipped: belowThresholdSkipped,
            alreadyProcessed: 0,
            totalOriginalBytes: totalOriginalBytes,
            totalTranscodeBytes: totalTranscodeBytes,
            potentialSavings: potentialSavings
        )

        await progress(DiscoveryProgress(
            phase: .complete,
            currentPage: allAssets.count,
            totalPages: allAssets.count,
            assetsScanned: allAssets.count,
            eligibleFound: eligible.count,
            message: "Discovery complete"
        ))

        logger.info("Discovery complete: \(eligible.count) eligible, \(motionPhotosSkipped) motion photos skipped, \(belowThresholdSkipped) below threshold")
        logger.info("Potential savings: \(FormatHelpers.formatBytes(potentialSavings))")

        return result
    }

    // MARK: - Parallel Processing Helper

    private enum AssetProcessingResult: Sendable {
        case eligible(AssetCandidate)
        case skipped(SkippedAsset, isMotionPhoto: Bool, isBelowThreshold: Bool)
    }

    private func processAsset(
        _ asset: AssetInfo,
        livePhotoVideoIDs: Set<String>,
        filters: FilterSettings
    ) async -> AssetProcessingResult {
        // Motion photo check
        if await safetyChecker.isMotionPhoto(asset, livePhotoVideoIDs: livePhotoVideoIDs) {
            return .skipped(SkippedAsset(
                id: asset.id,
                fileName: asset.originalFileName,
                originalSize: 0,
                transcodeSize: 0,
                reason: .motionPhoto
            ), isMotionPhoto: true, isBelowThreshold: false)
        }

        // Get full asset details (search results don't include exifInfo with file size)
        let fullAsset: AssetInfo
        do {
            fullAsset = try await apiClient.getAssetInfo(id: asset.id)
        } catch {
            return .skipped(SkippedAsset(
                id: asset.id,
                fileName: asset.originalFileName,
                originalSize: 0,
                transcodeSize: 0,
                reason: .error("Could not get asset info")
            ), isMotionPhoto: false, isBelowThreshold: false)
        }

        let originalSize = fullAsset.originalSize
        guard originalSize > 0 else {
            return .skipped(SkippedAsset(
                id: asset.id,
                fileName: fullAsset.originalFileName,
                originalSize: 0,
                transcodeSize: 0,
                reason: .error("No file size available")
            ), isMotionPhoto: false, isBelowThreshold: false)
        }

        // Get transcode size
        let transcodeSize: Int64
        do {
            transcodeSize = try await apiClient.getPlaybackVideoSize(id: asset.id)
        } catch {
            return .skipped(SkippedAsset(
                id: asset.id,
                fileName: fullAsset.originalFileName,
                originalSize: originalSize,
                transcodeSize: 0,
                reason: .noTranscode
            ), isMotionPhoto: false, isBelowThreshold: false)
        }

        guard transcodeSize > 0 else {
            return .skipped(SkippedAsset(
                id: asset.id,
                fileName: fullAsset.originalFileName,
                originalSize: originalSize,
                transcodeSize: 0,
                reason: .noTranscode
            ), isMotionPhoto: false, isBelowThreshold: false)
        }

        let savings = originalSize - transcodeSize
        let savingsPercent = Double(savings) / Double(originalSize) * 100

        // Create candidate for filter check
        let candidate = AssetCandidate(
            id: fullAsset.id,
            originalFileName: fullAsset.originalFileName,
            originalPath: fullAsset.originalPath,
            originalMimeType: fullAsset.originalMimeType ?? "video/unknown",
            originalSize: originalSize,
            transcodeSize: transcodeSize,
            savings: savings,
            savingsPercent: savingsPercent,
            duration: fullAsset.duration,
            createdAt: parseDate(from: fullAsset.exifInfo?.dateTimeOriginal) ?? Date()
        )

        // Apply filters
        if let skipReason = getSkipReason(candidate: candidate, filters: filters) {
            return .skipped(SkippedAsset(
                id: fullAsset.id,
                fileName: fullAsset.originalFileName,
                originalSize: originalSize,
                transcodeSize: transcodeSize,
                reason: skipReason
            ), isMotionPhoto: false, isBelowThreshold: true)
        }

        return .eligible(candidate)
    }

    // MARK: - Helpers

    private func getSkipReason(candidate: AssetCandidate, filters: FilterSettings) -> SkipReason? {
        // Note: Date range filtering is now done at the API level, not here

        // Check size thresholds
        if candidate.savings < filters.minimumSavingsBytes {
            return .belowSavingsThreshold(savings: candidate.savings, minRequired: filters.minimumSavingsBytes)
        }

        if candidate.savingsPercent < Double(filters.minimumSavingsPercent) {
            return .belowPercentThreshold(percent: candidate.savingsPercent, minRequired: filters.minimumSavingsPercent)
        }

        if candidate.originalSize > filters.maximumOriginalBytes {
            return .exceedsMaxSize(size: candidate.originalSize, maxAllowed: filters.maximumOriginalBytes)
        }

        return nil // Included
    }

    private func parseDate(from string: String?) -> Date? {
        guard let str = string else { return nil }

        let formatters = [
            "yyyy-MM-dd'T'HH:mm:ss.SSSZ",
            "yyyy-MM-dd'T'HH:mm:ssZ",
            "yyyy:MM:dd HH:mm:ss"
        ]

        for format in formatters {
            let formatter = DateFormatter()
            formatter.dateFormat = format
            if let date = formatter.date(from: str) {
                return date
            }
        }

        return nil
    }
}
