import Foundation

// MARK: - Filter Settings

struct FilterSettings: Codable {
    // Date Range
    var useDateRange: Bool = false
    var dateFrom: Date?
    var dateTo: Date?

    // Size Thresholds
    var minimumSavingsMB: Int = 10
    var minimumSavingsPercent: Int = 20
    var maximumOriginalGB: Int = 50

    // Asset Lists
    var skipAssetIDs: [String] = []
    var onlyAssetIDs: [String] = []

    // Computed
    var minimumSavingsBytes: Int64 {
        Int64(minimumSavingsMB) * 1024 * 1024
    }

    var maximumOriginalBytes: Int64 {
        Int64(maximumOriginalGB) * 1024 * 1024 * 1024
    }

    init() {
        self.useDateRange = false
        self.dateFrom = nil
        self.dateTo = nil
        self.minimumSavingsMB = 10
        self.minimumSavingsPercent = 20
        self.maximumOriginalGB = 50
        self.skipAssetIDs = []
        self.onlyAssetIDs = []
    }

    func shouldInclude(asset: AssetCandidate, savings: Int64, savingsPercent: Double) -> FilterResult {
        // Check skip list
        if skipAssetIDs.contains(asset.id) {
            return .excluded(reason: "Asset in skip list")
        }

        // Check only list (if specified)
        if !onlyAssetIDs.isEmpty && !onlyAssetIDs.contains(asset.id) {
            return .excluded(reason: "Asset not in only-process list")
        }

        // Check date range
        if useDateRange {
            if let from = dateFrom, asset.createdAt < from {
                return .excluded(reason: "Asset older than date range")
            }
            if let to = dateTo, asset.createdAt > to {
                return .excluded(reason: "Asset newer than date range")
            }
        }

        // Check size thresholds
        if savings < minimumSavingsBytes {
            return .excluded(reason: "Savings \(FormatHelpers.formatBytes(savings)) below minimum \(minimumSavingsMB) MB")
        }

        if savingsPercent < Double(minimumSavingsPercent) {
            return .excluded(reason: "Savings \(String(format: "%.1f", savingsPercent))% below minimum \(minimumSavingsPercent)%")
        }

        if asset.originalSize > maximumOriginalBytes {
            return .excluded(reason: "Original size \(FormatHelpers.formatBytes(asset.originalSize)) exceeds maximum \(maximumOriginalGB) GB")
        }

        return .included
    }
}

enum FilterResult {
    case included
    case excluded(reason: String)

    var isIncluded: Bool {
        if case .included = self { return true }
        return false
    }

    var reason: String? {
        if case .excluded(let reason) = self { return reason }
        return nil
    }
}
