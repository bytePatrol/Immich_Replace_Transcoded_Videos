import Foundation
import os
import Combine

actor SessionEngine {
    // MARK: - Published State
    @MainActor @Published private(set) var state: SessionEngineState = .idle
    @MainActor @Published private(set) var stats: SessionStats = SessionStats()
    @MainActor @Published private(set) var currentAsset: CurrentAssetInfo?

    // MARK: - Log Stream
    private let logContinuation: AsyncStream<LogEntry>.Continuation
    let logStream: AsyncStream<LogEntry>

    // MARK: - Dependencies
    private let apiClient: ImmichAPIClient
    private let discoveryEngine: DiscoveryEngine
    private let safetyChecker: SafetyChecker
    private let stateManager: StateManager
    private let backupManager: BackupManager
    private var replacer: AssetReplacer

    // MARK: - Session State
    private var currentSession: SessionState?
    private var isPaused = false
    private var isStopping = false
    private var consecutiveErrors = 0

    private let logger = Logger(subsystem: "com.immich-tools.transcode-replace", category: "SessionEngine")

    // MARK: - Initialization

    init(apiClient: ImmichAPIClient, stateManager: StateManager) {
        self.apiClient = apiClient
        self.stateManager = stateManager
        self.safetyChecker = SafetyChecker()
        self.discoveryEngine = DiscoveryEngine(apiClient: apiClient, safetyChecker: safetyChecker)
        self.backupManager = BackupManager()
        self.replacer = ReplaceAssetReplacer(apiClient: apiClient)

        // Create log stream
        var continuation: AsyncStream<LogEntry>.Continuation!
        self.logStream = AsyncStream { continuation = $0 }
        self.logContinuation = continuation
    }

    // MARK: - Discovery

    func scan(filters: FilterSettings, progress: ((DiscoveryProgress) async -> Void)? = nil) async throws -> DiscoveryResult {
        await setState(.scanning)
        log(.info, "Starting asset discovery...")

        do {
            let result = try await discoveryEngine.discoverEligibleAssets(filters: filters) { discoveryProgress in
                self.log(.debug, discoveryProgress.message)
                // Forward progress to caller if callback provided
                await progress?(discoveryProgress)
            }

            await setState(.ready(result))
            log(.success, "Discovery complete: \(result.eligible.count) eligible videos found")
            log(.info, "Potential savings: \(FormatHelpers.formatBytes(result.potentialSavings))")

            return result
        } catch {
            await setState(.error(error.localizedDescription))
            log(.error, "Discovery failed: \(error.localizedDescription)")
            throw error
        }
    }

    // MARK: - Processing

    func startProcessing(
        candidates: [AssetCandidate],
        settings: ProcessingSettings,
        serverURL: String,
        serverVersion: String
    ) async {
        guard !candidates.isEmpty else {
            log(.warning, "No candidates to process")
            return
        }

        await setState(.processing)
        isPaused = false
        isStopping = false
        consecutiveErrors = 0

        // Create session
        var session = await stateManager.createSession(serverURL: serverURL, serverVersion: serverVersion)
        session.status = .processing
        session.stats.totalEligible = candidates.count
        session.stats.startedAt = Date()
        session.stats.totalOriginalBytes = candidates.reduce(0) { $0 + $1.originalSize }
        session.stats.totalTranscodeBytes = candidates.reduce(0) { $0 + $1.transcodeSize }
        session.stats.potentialSavings = candidates.reduce(0) { $0 + $1.savings }

        // Initialize asset states
        for candidate in candidates {
            session.assets[candidate.id] = AssetState(
                assetID: candidate.id,
                status: .pending,
                originalFileName: candidate.originalFileName,
                originalPath: candidate.originalPath,
                originalSize: candidate.originalSize,
                originalMime: candidate.originalMimeType,
                transcodeSize: candidate.transcodeSize
            )
        }

        currentSession = session
        await updateStats(session.stats)

        log(.info, "Starting processing of \(candidates.count) videos with \(settings.concurrentWorkers) worker(s)...")
        if settings.dryRun {
            log(.warning, "DRY RUN MODE - No actual replacements will be made")
        }

        // Process candidates with configurable concurrency
        let workerCount = max(1, min(settings.concurrentWorkers, 4))

        if workerCount == 1 {
            // Sequential processing (original behavior)
            for candidate in candidates {
                if Task.isCancelled || isStopping {
                    log(.info, "Processing stopped")
                    break
                }

                while isPaused {
                    try? await Task.sleep(for: .milliseconds(500))
                    if isStopping { break }
                }

                await processCandidate(candidate, settings: settings)
            }
        } else {
            // Parallel processing with worker pool
            await processInParallel(candidates: candidates, settings: settings, workerCount: workerCount)
        }

        // Finalize session
        await finalizeSession(settings: settings)
    }

    /// Process candidates in parallel with a limited number of concurrent workers
    private func processInParallel(
        candidates: [AssetCandidate],
        settings: ProcessingSettings,
        workerCount: Int
    ) async {
        // Use an index to track which candidate to process next
        var nextIndex = 0
        let totalCount = candidates.count

        await withTaskGroup(of: Void.self) { group in
            // Start initial batch of workers
            for _ in 0..<workerCount {
                if nextIndex >= totalCount { break }
                if Task.isCancelled || isStopping { break }

                let candidate = candidates[nextIndex]
                nextIndex += 1

                group.addTask {
                    await self.processCandidate(candidate, settings: settings)
                }
            }

            // As each worker completes, start the next candidate
            for await _ in group {
                // Check for pause
                while isPaused {
                    try? await Task.sleep(for: .milliseconds(500))
                    if isStopping { break }
                }

                // Check for stop/cancel
                if Task.isCancelled || isStopping {
                    log(.info, "Processing stopped")
                    group.cancelAll()
                    break
                }

                // Start next candidate if available
                if nextIndex < totalCount {
                    let candidate = candidates[nextIndex]
                    nextIndex += 1

                    group.addTask {
                        await self.processCandidate(candidate, settings: settings)
                    }
                }
            }
        }
    }

    private func processCandidate(_ candidate: AssetCandidate, settings: ProcessingSettings) async {
        let assetID = candidate.id

        log(.info, "Processing: \(candidate.originalFileName)")
        await updateCurrentAsset(CurrentAssetInfo(
            id: assetID,
            fileName: candidate.originalFileName,
            originalSize: candidate.originalSize,
            transcodeSize: candidate.transcodeSize,
            step: .verifying,
            progress: 0
        ))

        // Update asset state to in progress
        updateAssetState(assetID, status: .inProgress)

        do {
            // Step 1: Verify asset still exists and has transcode
            await updateCurrentStep(.verifying, progress: 0)
            let asset = try await apiClient.getAssetInfo(id: assetID)

            // Capture original metadata (GPS, date, etc.) to restore after replacement
            let originalExifInfo = asset.exifInfo
            let metadataToRestore = AssetMetadataUpdate(from: originalExifInfo)

            // Parse original capture date to preserve it during replacement
            var originalCaptureDate: Date? = nil
            if let dateString = asset.exifInfo?.dateTimeOriginal {
                let formatter = ISO8601DateFormatter()
                formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
                originalCaptureDate = formatter.date(from: dateString)
                // Try without fractional seconds if that fails
                if originalCaptureDate == nil {
                    formatter.formatOptions = [.withInternetDateTime]
                    originalCaptureDate = formatter.date(from: dateString)
                }
            }

            // Log if we have GPS data to preserve
            if let lat = originalExifInfo?.latitude, let lon = originalExifInfo?.longitude {
                log(.debug, "Preserving GPS: \(lat), \(lon)")
            }

            // Step 2: Backup original (if enabled)
            var backupPath: String? = nil
            if settings.backupEnabled {
                await updateCurrentStep(.backingUp, progress: 0)

                let originalExt = (candidate.originalPath as NSString).pathExtension
                let backupURL = try await backupManager.backupOriginal(
                    assetID: assetID,
                    sessionID: currentSession!.sessionID,
                    originalExtension: originalExt,
                    from: apiClient,
                    to: settings.backupDirectory
                ) { [weak self] progress in
                    self?.updateProgressAsync(.backingUp, progress: progress)
                }

                // Verify backup
                _ = try await backupManager.verifyBackup(at: backupURL, expectedSize: candidate.originalSize)
                backupPath = backupURL.path
                log(.debug, "Backup verified: \(backupURL.lastPathComponent)")
            }

            // Step 3: Download transcode to temp file
            await updateCurrentStep(.downloading, progress: 0)
            let tempDir = FileManager.default.temporaryDirectory
            let tempURL = tempDir.appendingPathComponent("\(assetID).mp4")

            // Clean up any existing temp file
            try? FileManager.default.removeItem(at: tempURL)

            try await apiClient.downloadPlaybackVideo(id: assetID, to: tempURL) { [weak self] progress in
                self?.updateProgressAsync(.downloading, progress: progress)
            }

            // Skip actual replacement in dry run mode
            if settings.dryRun {
                log(.success, "DRY RUN: Would replace \(candidate.originalFileName) (saving \(FormatHelpers.formatBytes(candidate.savings)))")
                updateAssetState(assetID, status: .succeeded, savings: candidate.savings, backupPath: backupPath)
                try? FileManager.default.removeItem(at: tempURL)
                consecutiveErrors = 0
                return
            }

            // Step 4: Replace original with transcode (preserving original capture date)
            await updateCurrentStep(.uploading, progress: 0)
            let result = try await replacer.replace(assetID: assetID, withFileAt: tempURL, originalDate: originalCaptureDate) { [weak self] progress in
                self?.updateProgressAsync(.uploading, progress: progress)
            }

            // Step 5: Verify replacement
            if settings.verifyAfterReplace {
                await updateCurrentStep(.finalizing, progress: 0)
                let updatedAsset = try await apiClient.getAssetInfo(id: assetID)

                let validationResult = await safetyChecker.validatePostReplace(
                    originalID: assetID,
                    updatedAsset: updatedAsset
                )

                guard validationResult.isSuccess else {
                    if case .failed(let reason) = validationResult {
                        throw AppError.verificationFailed(reason)
                    }
                    throw AppError.verificationFailed("Unknown verification failure")
                }
            }

            // Step 6: Restore original metadata (GPS, date, description, etc.)
            if metadataToRestore.hasMetadataToPreserve {
                await updateCurrentStep(.finalizing, progress: 0.5)
                do {
                    try await apiClient.updateAssetMetadata(id: assetID, metadata: metadataToRestore)
                    if let lat = originalExifInfo?.latitude, let lon = originalExifInfo?.longitude {
                        log(.debug, "Restored GPS coordinates: \(lat), \(lon)")
                    }
                    if originalExifInfo?.dateTimeOriginal != nil {
                        log(.debug, "Restored original capture date")
                    }
                } catch {
                    // Log warning but don't fail the replacement - the video was replaced successfully
                    log(.warning, "Failed to restore metadata for \(candidate.originalFileName): \(error.localizedDescription)")
                }
            }

            // Update state based on verification setting
            if settings.verifyAfterReplace {
                updateAssetState(assetID, status: .succeeded, savings: candidate.savings, backupPath: backupPath, verified: true)
            } else {
                updateAssetState(assetID, status: .succeeded, savings: candidate.savings, backupPath: backupPath)
            }

            // Cleanup temp file
            try? FileManager.default.removeItem(at: tempURL)

            log(.success, "Replaced \(candidate.originalFileName) — saved \(FormatHelpers.formatBytes(candidate.savings))")
            consecutiveErrors = 0

        } catch {
            handleAssetError(candidate: candidate, error: error)
        }

        await updateCurrentAsset(nil)
    }

    private func handleAssetError(candidate: AssetCandidate, error: Error) {
        log(.error, "Failed \(candidate.originalFileName): \(error.localizedDescription)")
        updateAssetState(candidate.id, status: .failed, error: error.localizedDescription)

        consecutiveErrors += 1

        // Check for consecutive error threshold
        if consecutiveErrors >= 10 {
            log(.warning, "Pausing after \(consecutiveErrors) consecutive errors")
            pause()
        }
    }

    private func finalizeSession(settings: ProcessingSettings) async {
        guard var session = currentSession else { return }

        session.status = isStopping ? .cancelled : .completed
        session.stats.completedAt = Date()
        session.stats.elapsedSeconds = session.stats.completedAt?.timeIntervalSince(session.stats.startedAt ?? Date()) ?? 0
        session.updatedAt = Date()

        // Save final session state
        do {
            try await stateManager.saveSession(session)

            // Save backup manifest
            if settings.backupEnabled {
                try await backupManager.saveManifest(session: session, baseDirectory: settings.backupDirectory)

                // Auto-delete backups after successful verification if enabled
                if settings.autoDeleteBackups && settings.verifyAfterReplace {
                    let freedBytes = try await backupManager.cleanupVerifiedBackups(
                        session: session,
                        baseDirectory: settings.backupDirectory
                    )
                    if freedBytes > 0 {
                        log(.info, "Auto-deleted verified backups: \(FormatHelpers.formatBytes(freedBytes)) freed")
                    }
                }
            }
        } catch {
            log(.error, "Failed to save session: \(error.localizedDescription)")
        }

        let result = SessionResult(
            sessionID: session.sessionID,
            startedAt: session.stats.startedAt ?? Date(),
            completedAt: session.stats.completedAt ?? Date(),
            stats: session.stats,
            status: session.status
        )

        await setState(.completed(result))
        await updateCurrentAsset(nil)

        log(.success, "Session complete: \(session.stats.succeeded) succeeded, \(session.stats.failed) failed, \(session.stats.skipped) skipped")
        log(.info, "Total saved: \(FormatHelpers.formatBytes(session.stats.bytesSaved))")
    }

    // MARK: - Control Methods

    func pause() {
        isPaused = true
        Task { await setState(.paused) }
        log(.info, "Processing paused")
    }

    func resume() {
        isPaused = false
        Task { await setState(.processing) }
        log(.info, "Processing resumed")
    }

    func stop() {
        isStopping = true
        isPaused = false
        Task { await setState(.stopping) }
        log(.info, "Stopping after current asset...")
    }

    // MARK: - Undo Operations

    func undoSession(sessionID: String, config: AppConfig) async throws {
        guard let session = try await stateManager.loadSession(sessionID: sessionID) else {
            throw AppError.sessionNotFound(sessionID)
        }

        log(.info, "Starting undo for session \(sessionID)...")

        for (assetID, assetState) in session.assets {
            guard assetState.status == .succeeded,
                  let backupPath = assetState.backupPath else {
                continue
            }

            let backupURL = URL(fileURLWithPath: backupPath)
            guard FileManager.default.fileExists(atPath: backupURL.path) else {
                log(.warning, "Backup not found for \(assetID), skipping")
                continue
            }

            log(.info, "Restoring \(assetState.originalFileName)...")

            do {
                try await backupManager.restoreFromBackup(
                    assetID: assetID,
                    backupURL: backupURL,
                    via: replacer
                ) { _ in }

                log(.success, "Restored \(assetState.originalFileName)")
            } catch {
                log(.error, "Failed to restore \(assetID): \(error.localizedDescription)")
            }
        }

        log(.info, "Undo complete for session \(sessionID)")
    }

    // MARK: - State Updates

    @MainActor
    private func setState(_ newState: SessionEngineState) {
        state = newState
    }

    @MainActor
    private func updateStats(_ newStats: SessionStats) {
        stats = newStats
    }

    @MainActor
    private func updateCurrentAsset(_ asset: CurrentAssetInfo?) {
        currentAsset = asset
    }

    private func updateCurrentStep(_ step: ProcessingStep, progress: Double) async {
        await MainActor.run {
            if var asset = currentAsset {
                asset.step = step
                asset.progress = progress
                currentAsset = asset
            }
        }
    }

    /// Non-blocking progress update for use in synchronous callbacks
    /// This is safe to call from any thread/queue without creating overhead
    nonisolated private func updateProgressAsync(_ step: ProcessingStep, progress: Double) {
        Task { @MainActor in
            if var asset = self.currentAsset {
                asset.step = step
                asset.progress = progress
                self.currentAsset = asset
            }
        }
    }

    private func updateAssetState(
        _ assetID: String,
        status: AssetStatus,
        savings: Int64 = 0,
        backupPath: String? = nil,
        verified: Bool = false,
        error: String? = nil
    ) {
        guard var session = currentSession,
              var assetState = session.assets[assetID] else { return }

        assetState.status = status
        assetState.savingsBytes = savings
        assetState.backupPath = backupPath
        assetState.verified = verified
        assetState.error = error
        assetState.lastAttempt = Date()

        if status == .succeeded { assetState.replacedAt = Date() }

        session.assets[assetID] = assetState

        // Update session stats - only count final statuses (not inProgress)
        switch status {
        case .succeeded:
            session.stats.succeeded += 1
            session.stats.bytesSaved += savings
            session.stats.processed += 1
        case .failed:
            session.stats.failed += 1
            session.stats.processed += 1
        case .skipped:
            session.stats.skipped += 1
            session.stats.processed += 1
        case .undone:
            // Undone assets were previously succeeded, adjust stats
            session.stats.succeeded -= 1
            session.stats.bytesSaved -= savings
        case .inProgress, .pending:
            // Don't count as processed yet
            break
        }
        session.stats.elapsedSeconds = Date().timeIntervalSince(session.stats.startedAt ?? Date())

        currentSession = session

        Task {
            await updateStats(session.stats)
            try? await stateManager.saveSession(session)
        }
    }

    // MARK: - Logging

    private func log(_ level: LogLevel, _ message: String, assetID: String? = nil) {
        let entry = LogEntry(level: level, message: message, assetID: assetID)
        logContinuation.yield(entry)

        // Also log to system
        switch level {
        case .debug: logger.debug("\(message)")
        case .info: logger.info("\(message)")
        case .success: logger.info("✓ \(message)")
        case .warning: logger.warning("\(message)")
        case .error: logger.error("\(message)")
        }

        // Persist to log file
        if let session = currentSession {
            Task {
                await stateManager.appendLog(entry, to: session.sessionID)
            }
        }
    }
}
