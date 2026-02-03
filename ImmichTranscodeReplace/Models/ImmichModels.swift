import Foundation

// MARK: - Server Responses

struct PingResponse: Codable {
    let res: String
}

struct ServerVersion: Codable, Equatable {
    let major: Int
    let minor: Int
    let patch: Int

    var versionString: String {
        "v\(major).\(minor).\(patch)"
    }

    static func >= (lhs: ServerVersion, rhs: ServerVersion) -> Bool {
        if lhs.major != rhs.major { return lhs.major > rhs.major }
        if lhs.minor != rhs.minor { return lhs.minor > rhs.minor }
        return lhs.patch >= rhs.patch
    }
}

// MARK: - Asset Models

struct AssetInfo: Codable, Identifiable {
    let id: String
    let type: AssetType
    let originalPath: String
    let originalFileName: String
    let originalMimeType: String?
    let checksum: String
    let duration: String?
    let exifInfo: ExifInfo?
    let livePhotoVideoId: String?
    let isOffline: Bool?
    let isTrashed: Bool?

    var hasEncodedVideo: Bool {
        // This will be set based on the search result, not from asset info directly
        true
    }

    var originalSize: Int64 {
        exifInfo?.fileSizeInByte ?? 0
    }
}

enum AssetType: String, Codable {
    case VIDEO
    case IMAGE
    case AUDIO
    case OTHER
}

struct ExifInfo: Codable {
    let fileSizeInByte: Int64?
    let dateTimeOriginal: String?
    let make: String?
    let model: String?

    // GPS coordinates
    let latitude: Double?
    let longitude: Double?

    // Additional camera/lens info
    let lensModel: String?
    let fNumber: Double?
    let focalLength: Double?
    let iso: Int?
    let exposureTime: String?

    // Location info
    let city: String?
    let state: String?
    let country: String?

    // Additional metadata
    let description: String?
    let rating: Int?
}

// MARK: - Asset Metadata Update

/// Request body for updating asset metadata via PUT /assets/{id}
struct AssetMetadataUpdate: Encodable {
    let dateTimeOriginal: String?
    let latitude: Double?
    let longitude: Double?
    let description: String?
    let rating: Int?

    init(from exifInfo: ExifInfo?) {
        self.dateTimeOriginal = exifInfo?.dateTimeOriginal
        self.latitude = exifInfo?.latitude
        self.longitude = exifInfo?.longitude
        self.description = exifInfo?.description
        self.rating = exifInfo?.rating
    }

    /// Returns true if there's any metadata worth preserving
    var hasMetadataToPreserve: Bool {
        dateTimeOriginal != nil || latitude != nil || longitude != nil || description != nil || rating != nil
    }

    // Custom encoding to exclude nil fields (Immich API may not accept nulls)
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        if let dateTimeOriginal = dateTimeOriginal {
            try container.encode(dateTimeOriginal, forKey: .dateTimeOriginal)
        }
        if let latitude = latitude {
            try container.encode(latitude, forKey: .latitude)
        }
        if let longitude = longitude {
            try container.encode(longitude, forKey: .longitude)
        }
        if let description = description {
            try container.encode(description, forKey: .description)
        }
        if let rating = rating {
            try container.encode(rating, forKey: .rating)
        }
    }

    private enum CodingKeys: String, CodingKey {
        case dateTimeOriginal, latitude, longitude, description, rating
    }
}

/// Response from asset update (returns the updated asset info)
struct AssetUpdateResponse: Codable {
    let id: String
}

// MARK: - Search Models

struct SearchRequest: Encodable {
    let type: String
    let page: Int
    let size: Int
    let takenAfter: String?
    let takenBefore: String?

    init(type: String = "VIDEO", page: Int = 1, size: Int = 100, takenAfter: Date? = nil, takenBefore: Date? = nil) {
        self.type = type
        self.page = page
        self.size = size

        // Format dates as ISO8601 for the API
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        self.takenAfter = takenAfter.map { formatter.string(from: $0) }
        self.takenBefore = takenBefore.map { formatter.string(from: $0) }
    }

    // Custom encoding to exclude nil date fields (Immich API requires fields to be absent, not null)
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(page, forKey: .page)
        try container.encode(size, forKey: .size)
        if let takenAfter = takenAfter {
            try container.encode(takenAfter, forKey: .takenAfter)
        }
        if let takenBefore = takenBefore {
            try container.encode(takenBefore, forKey: .takenBefore)
        }
    }

    private enum CodingKeys: String, CodingKey {
        case type, page, size, takenAfter, takenBefore
    }
}

struct SearchResponse: Codable {
    let assets: SearchAssets
}

struct SearchAssets: Codable {
    let items: [AssetInfo]
    let total: Int?
    let count: Int?  // Some Immich versions use 'count' instead of 'total'
    let nextPage: String?

    var totalCount: Int {
        total ?? count ?? items.count
    }
}

// MARK: - Replace Response

struct ReplaceResult: Codable {
    let status: String
    let id: String  // Note: This is the TRASHED old asset ID, not the active one
}

// MARK: - Permissions

struct PermissionSet {
    var canRead: Bool = false
    var canReplace: Bool = false
    var canDownload: Bool = false

    var allPermissionsGranted: Bool {
        canRead && canReplace && canDownload
    }

    var missingPermissions: [String] {
        var missing: [String] = []
        if !canRead { missing.append("asset.read") }
        if !canReplace { missing.append("asset.replace") }
        if !canDownload { missing.append("asset.download") }
        return missing
    }
}

// MARK: - API Errors

enum ImmichAPIError: LocalizedError {
    case invalidURL
    case invalidResponse
    case httpError(statusCode: Int, message: String?)
    case decodingError(Error)
    case networkError(Error)
    case unauthorized
    case forbidden
    case notFound
    case serverError(Int)
    case timeout
    case cancelled

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "Invalid server URL"
        case .invalidResponse:
            return "Invalid response from server"
        case .httpError(let code, let message):
            if let msg = message {
                return "HTTP \(code): \(msg)"
            }
            return "HTTP error \(code)"
        case .decodingError(let error):
            return "Failed to decode response: \(error.localizedDescription)"
        case .networkError(let error):
            return "Network error: \(error.localizedDescription)"
        case .unauthorized:
            return "Invalid API key or unauthorized"
        case .forbidden:
            return "Access forbidden - check API key permissions"
        case .notFound:
            return "Resource not found"
        case .serverError(let code):
            return "Server error (\(code))"
        case .timeout:
            return "Request timed out"
        case .cancelled:
            return "Request was cancelled"
        }
    }

    var isRetryable: Bool {
        switch self {
        case .serverError, .timeout, .networkError:
            return true
        default:
            return false
        }
    }
}
