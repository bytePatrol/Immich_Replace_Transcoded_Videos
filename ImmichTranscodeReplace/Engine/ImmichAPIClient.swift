import Foundation
import os

// MARK: - Debug File Helper

extension String {
    func append(toFile path: String) throws {
        let url = URL(fileURLWithPath: path)
        if FileManager.default.fileExists(atPath: path) {
            let handle = try FileHandle(forWritingTo: url)
            handle.seekToEndOfFile()
            handle.write(self.data(using: .utf8)!)
            handle.closeFile()
        } else {
            try self.write(toFile: path, atomically: true, encoding: .utf8)
        }
    }
}

// MARK: - Rate Limiter

actor RateLimiter {
    private let maxRequestsPerSecond: Double
    private var tokens: Double
    private var lastRefill: ContinuousClock.Instant

    init(maxRequestsPerSecond: Int = 100) {
        self.maxRequestsPerSecond = Double(maxRequestsPerSecond)
        self.tokens = Double(maxRequestsPerSecond)
        self.lastRefill = .now
    }

    func acquire() async {
        // Refill tokens based on elapsed time (fractional seconds for smoother rate limiting)
        let now = ContinuousClock.now
        let elapsed = now - lastRefill
        let elapsedSeconds = Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18
        let tokensToAdd = elapsedSeconds * maxRequestsPerSecond

        if tokensToAdd > 0 {
            tokens = min(maxRequestsPerSecond, tokens + tokensToAdd)
            lastRefill = now
        }

        // Wait only if truly exhausted, with minimal sleep
        while tokens < 1 {
            try? await Task.sleep(for: .milliseconds(10))
            let currentTime = ContinuousClock.now
            let newElapsed = currentTime - lastRefill
            let newElapsedSeconds = Double(newElapsed.components.seconds) + Double(newElapsed.components.attoseconds) / 1e18
            let newTokens = newElapsedSeconds * maxRequestsPerSecond
            if newTokens > 0 {
                tokens = min(maxRequestsPerSecond, tokens + newTokens)
                lastRefill = currentTime
            }
        }

        tokens -= 1
    }
}

// MARK: - SSL Trust Delegate

private class SSLTrustDelegate: NSObject, URLSessionDelegate {
    func urlSession(_ session: URLSession, didReceive challenge: URLAuthenticationChallenge, completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        // Accept self-signed certificates for server trust challenges
        if challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
           let serverTrust = challenge.protectionSpace.serverTrust {
            let credential = URLCredential(trust: serverTrust)
            completionHandler(.useCredential, credential)
        } else {
            completionHandler(.performDefaultHandling, nil)
        }
    }
}

// MARK: - Immich API Client

actor ImmichAPIClient {
    private var session: URLSession
    private var uploadSession: URLSession
    private var downloadSession: URLSession
    private var baseURL: URL?
    private var apiKey: String?
    private let rateLimiter: RateLimiter
    private let sslDelegate = SSLTrustDelegate()
    private let uploadDelegate: UploadSessionDelegate
    private let downloadDelegate: ReusableDownloadDelegate

    private let logger = Logger(subsystem: "com.immich-tools.transcode-replace", category: "APIClient")

    init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 600
        config.httpMaximumConnectionsPerHost = 6
        config.httpShouldUsePipelining = true
        self.session = URLSession(configuration: config, delegate: sslDelegate, delegateQueue: nil)

        // Dedicated upload session with progress tracking support
        self.uploadDelegate = UploadSessionDelegate()
        let uploadConfig = URLSessionConfiguration.default
        uploadConfig.timeoutIntervalForRequest = 300
        uploadConfig.timeoutIntervalForResource = 1800
        uploadConfig.httpMaximumConnectionsPerHost = 4
        self.uploadSession = URLSession(configuration: uploadConfig, delegate: uploadDelegate, delegateQueue: nil)

        // Dedicated download session - reused for all downloads
        self.downloadDelegate = ReusableDownloadDelegate()
        let downloadConfig = URLSessionConfiguration.default
        downloadConfig.timeoutIntervalForRequest = 300
        downloadConfig.timeoutIntervalForResource = 3600
        downloadConfig.httpMaximumConnectionsPerHost = 6
        self.downloadSession = URLSession(configuration: downloadConfig, delegate: downloadDelegate, delegateQueue: nil)

        self.rateLimiter = RateLimiter()
    }

    // MARK: - Configuration

    func configure(baseURL: URL, apiKey: String, timeout: TimeInterval = 120) {
        self.baseURL = baseURL
        self.apiKey = apiKey

        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = timeout
        config.timeoutIntervalForResource = timeout * 5
        config.httpMaximumConnectionsPerHost = 6
        config.httpShouldUsePipelining = true
        self.session = URLSession(configuration: config, delegate: sslDelegate, delegateQueue: nil)

        // Reconfigure upload session with new timeout
        let uploadConfig = URLSessionConfiguration.default
        uploadConfig.timeoutIntervalForRequest = timeout * 2
        uploadConfig.timeoutIntervalForResource = timeout * 10
        uploadConfig.httpMaximumConnectionsPerHost = 4
        self.uploadSession = URLSession(configuration: uploadConfig, delegate: uploadDelegate, delegateQueue: nil)

        // Reconfigure download session with new timeout
        let downloadConfig = URLSessionConfiguration.default
        downloadConfig.timeoutIntervalForRequest = timeout * 2
        downloadConfig.timeoutIntervalForResource = timeout * 20
        downloadConfig.httpMaximumConnectionsPerHost = 6
        self.downloadSession = URLSession(configuration: downloadConfig, delegate: downloadDelegate, delegateQueue: nil)
    }

    var isConfigured: Bool {
        baseURL != nil && apiKey != nil
    }

    // MARK: - Connection Tests

    func ping() async throws -> Bool {
        let response: PingResponse = try await get(endpoint: "/server/ping")
        return response.res == "pong"
    }

    func getServerVersion() async throws -> ServerVersion {
        return try await get(endpoint: "/server/version")
    }

    // MARK: - Discovery

    func searchTranscodedVideos(page: Int, size: Int, dateFrom: Date? = nil, dateTo: Date? = nil) async throws -> SearchResponse {
        // Search for videos with optional date filtering
        let debugLog = NSHomeDirectory() + "/Desktop/immich_api_debug.log"

        let request = SearchRequest(type: "VIDEO", page: page, size: size, takenAfter: dateFrom, takenBefore: dateTo)

        // Log the actual JSON being sent
        if let jsonData = try? JSONEncoder().encode(request),
           let jsonString = String(data: jsonData, encoding: .utf8) {
            let msg1 = "[\(Date())] [API] Search request JSON: \(jsonString)\n"
            try? msg1.append(toFile: debugLog)
        }

        let result: SearchResponse = try await post(endpoint: "/search/metadata", body: request)

        let msg2 = "[\(Date())] [API] Search returned \(result.assets.items.count) items, total: \(result.assets.totalCount)\n"
        try? msg2.append(toFile: debugLog)
        return result
    }

    func getAssetInfo(id: String) async throws -> AssetInfo {
        return try await get(endpoint: "/assets/\(id)")
    }

    func getPlaybackVideoSize(id: String) async throws -> Int64 {
        guard let url = try makeURL(endpoint: "/assets/\(id)/video/playback") else {
            throw ImmichAPIError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "HEAD"
        addAuthHeaders(to: &request)

        await rateLimiter.acquire()

        let (_, response) = try await session.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw ImmichAPIError.invalidResponse
        }

        if httpResponse.statusCode != 200 {
            throw httpError(from: httpResponse)
        }

        if let contentLength = httpResponse.value(forHTTPHeaderField: "Content-Length"),
           let size = Int64(contentLength) {
            return size
        }

        return 0
    }

    // MARK: - Downloads (Streaming)

    func downloadOriginal(id: String, to destination: URL, progress: @escaping (Double) -> Void) async throws {
        try await downloadFile(endpoint: "/assets/\(id)/original", to: destination, progress: progress)
    }

    func downloadPlaybackVideo(id: String, to destination: URL, progress: @escaping (Double) -> Void) async throws {
        try await downloadFile(endpoint: "/assets/\(id)/video/playback", to: destination, progress: progress)
    }

    private func downloadFile(endpoint: String, to destination: URL, progress: @escaping (Double) -> Void) async throws {
        guard let url = try makeURL(endpoint: endpoint) else {
            throw ImmichAPIError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        addAuthHeaders(to: &request)

        await rateLimiter.acquire()
        logger.debug("Starting download: \(endpoint)")

        // Create destination directory if needed
        let destDir = destination.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: destDir, withIntermediateDirectories: true)

        // Create download task using reusable session
        let task = downloadSession.downloadTask(with: request)
        let taskId = task.taskIdentifier

        // Download with progress tracking using continuation and reusable session
        let (tempURL, response) = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<(URL, URLResponse), Error>) in
            downloadDelegate.registerDownload(
                taskIdentifier: taskId,
                progress: progress,
                completion: { url, response, error in
                    if let error = error {
                        continuation.resume(throwing: error)
                    } else if let url = url, let response = response {
                        continuation.resume(returning: (url, response))
                    } else {
                        continuation.resume(throwing: ImmichAPIError.invalidResponse)
                    }
                }
            )
            task.resume()
        }

        // Clean up handler
        downloadDelegate.unregisterDownload(taskIdentifier: taskId)

        guard let httpResponse = response as? HTTPURLResponse else {
            try? FileManager.default.removeItem(at: tempURL)
            throw ImmichAPIError.invalidResponse
        }

        if httpResponse.statusCode != 200 {
            try? FileManager.default.removeItem(at: tempURL)
            throw httpError(from: httpResponse)
        }

        // Move downloaded file to destination
        try? FileManager.default.removeItem(at: destination)
        try FileManager.default.moveItem(at: tempURL, to: destination)

        // Clean up temp file if move created a copy
        try? FileManager.default.removeItem(at: tempURL)

        let fileSize = (try? FileManager.default.attributesOfItem(atPath: destination.path)[.size] as? Int64) ?? 0

        await MainActor.run { progress(1.0) }
        logger.debug("Download complete: \(fileSize) bytes")
    }

    // MARK: - Replace (Streaming Upload)

    func replaceAsset(id: String, with fileURL: URL, originalDate: Date? = nil, progress: @escaping (Double) -> Void) async throws -> ReplaceResult {
        guard let url = try makeURL(endpoint: "/assets/\(id)/original") else {
            throw ImmichAPIError.invalidURL
        }

        // Get file attributes for metadata
        let fileAttributes = try FileManager.default.attributesOfItem(atPath: fileURL.path)
        let fileSize = fileAttributes[.size] as? Int64 ?? 0
        let fileModDate = fileAttributes[.modificationDate] as? Date ?? Date()

        // Use original capture date if provided, otherwise fall back to file creation date
        let fileCreateDate = originalDate ?? fileAttributes[.creationDate] as? Date ?? Date()

        // Build multipart form data
        let boundary = "Boundary-\(UUID().uuidString)"
        var request = URLRequest(url: url)
        request.httpMethod = "PUT"
        addAuthHeaders(to: &request)
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

        // Create multipart body with required metadata fields
        let bodyData = try createReplaceMultipartBody(
            fileURL: fileURL,
            assetId: id,
            fileCreatedAt: fileCreateDate,
            fileModifiedAt: fileModDate,
            boundary: boundary
        )

        await rateLimiter.acquire()
        logger.debug("Starting upload: \(fileURL.lastPathComponent) (\(fileSize) bytes)")

        // Use reused upload session for connection reuse benefits
        let (data, response) = try await uploadSession.upload(for: request, from: bodyData)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw ImmichAPIError.invalidResponse
        }

        if httpResponse.statusCode != 200 {
            let errorMessage = String(data: data, encoding: .utf8)
            throw ImmichAPIError.httpError(statusCode: httpResponse.statusCode, message: errorMessage)
        }

        // Report progress complete
        await MainActor.run { progress(1.0) }

        let result = try JSONDecoder().decode(ReplaceResult.self, from: data)
        logger.debug("Upload complete: \(result.status)")
        return result
    }

    private func createMultipartBody(fileURL: URL, fieldName: String, boundary: String) throws -> Data {
        var body = Data()

        let fileName = fileURL.lastPathComponent
        let mimeType = mimeTypeForFile(fileURL)

        // Opening boundary
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"\(fieldName)\"; filename=\"\(fileName)\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: \(mimeType)\r\n\r\n".data(using: .utf8)!)

        // File data
        let fileData = try Data(contentsOf: fileURL)
        body.append(fileData)

        // Closing boundary
        body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)

        return body
    }

    private func createReplaceMultipartBody(
        fileURL: URL,
        assetId: String,
        fileCreatedAt: Date,
        fileModifiedAt: Date,
        boundary: String
    ) throws -> Data {
        var body = Data()

        let fileName = fileURL.lastPathComponent
        let mimeType = mimeTypeForFile(fileURL)

        // ISO8601 date formatter for Immich API
        let isoFormatter = ISO8601DateFormatter()
        isoFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]

        // Helper to add a text field
        func addTextField(name: String, value: String) {
            body.append("--\(boundary)\r\n".data(using: .utf8)!)
            body.append("Content-Disposition: form-data; name=\"\(name)\"\r\n\r\n".data(using: .utf8)!)
            body.append("\(value)\r\n".data(using: .utf8)!)
        }

        // Add required metadata fields
        addTextField(name: "deviceAssetId", value: "\(assetId)-transcoded")
        addTextField(name: "deviceId", value: "ImmichTranscodeReplace")
        addTextField(name: "fileCreatedAt", value: isoFormatter.string(from: fileCreatedAt))
        addTextField(name: "fileModifiedAt", value: isoFormatter.string(from: fileModifiedAt))

        // Add file field
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"assetData\"; filename=\"\(fileName)\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: \(mimeType)\r\n\r\n".data(using: .utf8)!)

        // File data
        let fileData = try Data(contentsOf: fileURL)
        body.append(fileData)

        // Closing boundary
        body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)

        return body
    }

    private func mimeTypeForFile(_ url: URL) -> String {
        let ext = url.pathExtension.lowercased()
        switch ext {
        case "mp4": return "video/mp4"
        case "mov": return "video/quicktime"
        case "avi": return "video/x-msvideo"
        case "mkv": return "video/x-matroska"
        case "webm": return "video/webm"
        default: return "application/octet-stream"
        }
    }

    // MARK: - Asset Metadata Update

    /// Updates asset metadata (GPS, date, description, etc.) via PUT /assets/{id}
    /// This is used to restore metadata after replacing a video with its transcode
    func updateAssetMetadata(id: String, metadata: AssetMetadataUpdate) async throws {
        guard metadata.hasMetadataToPreserve else {
            logger.debug("No metadata to preserve for asset \(id)")
            return
        }

        guard let url = try makeURL(endpoint: "/assets/\(id)") else {
            throw ImmichAPIError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "PUT"
        addAuthHeaders(to: &request)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(metadata)

        await rateLimiter.acquire()
        logger.debug("Updating metadata for asset \(id)")

        let (data, response) = try await session.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw ImmichAPIError.invalidResponse
        }

        switch httpResponse.statusCode {
        case 200...299:
            logger.debug("Metadata updated successfully for asset \(id)")
        case 401:
            throw ImmichAPIError.unauthorized
        case 403:
            throw ImmichAPIError.forbidden
        case 404:
            throw ImmichAPIError.notFound
        default:
            let message = String(data: data, encoding: .utf8)
            throw ImmichAPIError.httpError(statusCode: httpResponse.statusCode, message: message)
        }
    }

    // MARK: - Permissions Validation

    func validatePermissions() async throws -> PermissionSet {
        var permissions = PermissionSet()

        // Test read permission - try to search
        do {
            _ = try await searchTranscodedVideos(page: 1, size: 1)
            permissions.canRead = true
        } catch ImmichAPIError.forbidden {
            permissions.canRead = false
        } catch ImmichAPIError.unauthorized {
            throw ImmichAPIError.unauthorized
        }

        // Test download permission - can't easily test without an asset
        // We'll assume if read works, download likely works
        permissions.canDownload = permissions.canRead

        // Test replace permission - we can't test without actually replacing
        // We'll validate this when we attempt the first replace
        permissions.canReplace = permissions.canRead

        return permissions
    }

    // MARK: - Generic Request Methods

    private func get<T: Decodable>(endpoint: String) async throws -> T {
        guard let url = try makeURL(endpoint: endpoint) else {
            throw ImmichAPIError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        addAuthHeaders(to: &request)

        await rateLimiter.acquire()

        let (data, response) = try await session.data(for: request)
        return try handleResponse(data: data, response: response)
    }

    private func post<T: Decodable, B: Encodable>(endpoint: String, body: B) async throws -> T {
        guard let url = try makeURL(endpoint: endpoint) else {
            throw ImmichAPIError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        addAuthHeaders(to: &request)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(body)

        await rateLimiter.acquire()

        let (data, response) = try await session.data(for: request)
        return try handleResponse(data: data, response: response)
    }

    private func makeURL(endpoint: String) throws -> URL? {
        guard let baseURL = baseURL else {
            throw ImmichAPIError.invalidURL
        }
        return baseURL.appendingPathComponent(endpoint)
    }

    private func addAuthHeaders(to request: inout URLRequest) {
        if let apiKey = apiKey {
            request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        }
        request.setValue("application/json", forHTTPHeaderField: "Accept")
    }

    private func handleResponse<T: Decodable>(data: Data, response: URLResponse) throws -> T {
        guard let httpResponse = response as? HTTPURLResponse else {
            throw ImmichAPIError.invalidResponse
        }

        switch httpResponse.statusCode {
        case 200...299:
            // Log raw response for debugging to file
            let debugLog = NSHomeDirectory() + "/Desktop/immich_api_debug.log"
            if let jsonString = String(data: data, encoding: .utf8) {
                let preview = String(jsonString.prefix(2000))
                try? "[\(Date())] [Response] \(preview)\n\n".append(toFile: debugLog)
            }
            do {
                return try JSONDecoder().decode(T.self, from: data)
            } catch {
                logger.error("Decoding error: \(error.localizedDescription)")
                // Log the full response on decode failure
                let errLog = NSHomeDirectory() + "/Desktop/immich_api_debug.log"
                if let jsonString = String(data: data, encoding: .utf8) {
                    try? "[\(Date())] [DECODE ERROR] \(error)\nResponse: \(jsonString)\n\n".append(toFile: errLog)
                }
                throw ImmichAPIError.decodingError(error)
            }
        case 401:
            throw ImmichAPIError.unauthorized
        case 403:
            throw ImmichAPIError.forbidden
        case 404:
            throw ImmichAPIError.notFound
        case 500...599:
            throw ImmichAPIError.serverError(httpResponse.statusCode)
        default:
            let message = String(data: data, encoding: .utf8)
            throw ImmichAPIError.httpError(statusCode: httpResponse.statusCode, message: message)
        }
    }

    private func httpError(from response: HTTPURLResponse) -> ImmichAPIError {
        switch response.statusCode {
        case 401: return .unauthorized
        case 403: return .forbidden
        case 404: return .notFound
        case 500...599: return .serverError(response.statusCode)
        default: return .httpError(statusCode: response.statusCode, message: nil)
        }
    }
}

// MARK: - Upload Session Delegate (Reusable)

private class UploadSessionDelegate: NSObject, URLSessionTaskDelegate, URLSessionDelegate {
    private var progressHandlers: [Int: (Double) -> Void] = [:]
    private let lock = NSLock()

    func registerProgress(for taskIdentifier: Int, handler: @escaping (Double) -> Void) {
        lock.lock()
        progressHandlers[taskIdentifier] = handler
        lock.unlock()
    }

    func unregisterProgress(for taskIdentifier: Int) {
        lock.lock()
        progressHandlers.removeValue(forKey: taskIdentifier)
        lock.unlock()
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didSendBodyData bytesSent: Int64, totalBytesSent: Int64, totalBytesExpectedToSend: Int64) {
        lock.lock()
        let handler = progressHandlers[task.taskIdentifier]
        lock.unlock()

        if let handler = handler {
            let currentProgress = Double(totalBytesSent) / Double(totalBytesExpectedToSend)
            DispatchQueue.main.async {
                handler(currentProgress)
            }
        }
    }

    // Accept self-signed certs
    func urlSession(_ session: URLSession, didReceive challenge: URLAuthenticationChallenge, completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        if challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
           let serverTrust = challenge.protectionSpace.serverTrust {
            let credential = URLCredential(trust: serverTrust)
            completionHandler(.useCredential, credential)
        } else {
            completionHandler(.performDefaultHandling, nil)
        }
    }
}

// MARK: - Reusable Download Delegate

private class ReusableDownloadDelegate: NSObject, URLSessionDownloadDelegate, URLSessionDelegate {
    private struct DownloadHandler {
        let progress: (Double) -> Void
        let completion: (URL?, URLResponse?, Error?) -> Void
        var lastProgressUpdate: CFAbsoluteTime = 0
    }

    private var handlers: [Int: DownloadHandler] = [:]
    private let lock = NSLock()

    // Throttle progress updates to max 10 per second
    private let progressUpdateInterval: CFAbsoluteTime = 0.1

    func registerDownload(
        taskIdentifier: Int,
        progress: @escaping (Double) -> Void,
        completion: @escaping (URL?, URLResponse?, Error?) -> Void
    ) {
        lock.lock()
        handlers[taskIdentifier] = DownloadHandler(progress: progress, completion: completion, lastProgressUpdate: 0)
        lock.unlock()
    }

    func unregisterDownload(taskIdentifier: Int) {
        lock.lock()
        handlers.removeValue(forKey: taskIdentifier)
        lock.unlock()
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        let now = CFAbsoluteTimeGetCurrent()

        lock.lock()
        guard var handler = handlers[downloadTask.taskIdentifier] else {
            lock.unlock()
            return
        }

        // Throttle progress updates - only update every 100ms
        guard now - handler.lastProgressUpdate >= progressUpdateInterval else {
            lock.unlock()
            return
        }

        handler.lastProgressUpdate = now
        handlers[downloadTask.taskIdentifier] = handler
        let progressCallback = handler.progress
        lock.unlock()

        guard totalBytesExpectedToWrite > 0 else { return }
        let currentProgress = Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)

        // Fire and forget - don't wait for main queue
        DispatchQueue.main.async {
            progressCallback(currentProgress)
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        lock.lock()
        let handler = handlers[downloadTask.taskIdentifier]
        lock.unlock()

        // Copy file to a persistent location before returning (temp file gets deleted)
        let tempCopy = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try? FileManager.default.copyItem(at: location, to: tempCopy)

        handler?.completion(tempCopy, downloadTask.response, nil)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        lock.lock()
        let handler = handlers[task.taskIdentifier]
        lock.unlock()

        if let error = error {
            handler?.completion(nil, task.response, error)
        }
    }

    // Accept self-signed certs
    func urlSession(_ session: URLSession, didReceive challenge: URLAuthenticationChallenge, completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        if challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
           let serverTrust = challenge.protectionSpace.serverTrust {
            let credential = URLCredential(trust: serverTrust)
            completionHandler(.useCredential, credential)
        } else {
            completionHandler(.performDefaultHandling, nil)
        }
    }
}
