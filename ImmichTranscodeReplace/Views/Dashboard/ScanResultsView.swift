import SwiftUI

struct ScanResultsView: View {
    let result: DiscoveryResult
    @Binding var isPresented: Bool
    @State private var selectedTab = 0
    @State private var sortOrder: SortOrder = .savingsDesc

    enum SortOrder {
        case savingsDesc, savingsAsc, nameAsc, sizeDesc
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Scan Results")
                        .font(.system(size: 18, weight: .semibold))
                    Text("\(result.totalScanned) videos analyzed")
                        .font(.system(size: 13))
                        .foregroundStyle(Color("TextSecondary"))
                }

                Spacer()

                // Summary badges
                HStack(spacing: 12) {
                    SummaryBadge(
                        count: result.eligible.count,
                        label: "Eligible",
                        color: Color("Success")
                    )
                    SummaryBadge(
                        count: result.skipped.count,
                        label: "Skipped",
                        color: Color("TextTertiary")
                    )
                }

                Spacer()

                Button {
                    isPresented = false
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 20))
                        .foregroundStyle(Color("TextTertiary"))
                }
                .buttonStyle(.plain)
            }
            .padding(20)
            .background(Color("Surface"))

            Divider()

            // Tab picker
            Picker("", selection: $selectedTab) {
                Text("Eligible (\(result.eligible.count))").tag(0)
                Text("Skipped (\(result.skipped.count))").tag(1)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)

            // Sort options
            HStack {
                Text("Sort by:")
                    .font(.system(size: 12))
                    .foregroundStyle(Color("TextSecondary"))

                Picker("", selection: $sortOrder) {
                    Text("Savings (High to Low)").tag(SortOrder.savingsDesc)
                    Text("Savings (Low to High)").tag(SortOrder.savingsAsc)
                    Text("Name").tag(SortOrder.nameAsc)
                    Text("Size").tag(SortOrder.sizeDesc)
                }
                .pickerStyle(.menu)
                .frame(width: 180)

                Spacer()

                if selectedTab == 0 {
                    Text("Total savings: \(FormatHelpers.formatBytes(result.potentialSavings))")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color("Success"))
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 8)

            Divider()

            // Content
            if selectedTab == 0 {
                EligibleListView(assets: sortedEligible)
            } else {
                SkippedListView(assets: sortedSkipped)
            }
        }
        .frame(width: 800, height: 600)
        .background(Color("Background"))
    }

    var sortedEligible: [AssetCandidate] {
        switch sortOrder {
        case .savingsDesc:
            return result.eligible.sorted { $0.savings > $1.savings }
        case .savingsAsc:
            return result.eligible.sorted { $0.savings < $1.savings }
        case .nameAsc:
            return result.eligible.sorted { $0.originalFileName < $1.originalFileName }
        case .sizeDesc:
            return result.eligible.sorted { $0.originalSize > $1.originalSize }
        }
    }

    var sortedSkipped: [SkippedAsset] {
        switch sortOrder {
        case .savingsDesc, .savingsAsc:
            return result.skipped.sorted { $0.originalSize > $1.originalSize }
        case .nameAsc:
            return result.skipped.sorted { $0.fileName < $1.fileName }
        case .sizeDesc:
            return result.skipped.sorted { $0.originalSize > $1.originalSize }
        }
    }
}

// MARK: - Summary Badge

struct SummaryBadge: View {
    let count: Int
    let label: String
    let color: Color

    var body: some View {
        HStack(spacing: 6) {
            Text("\(count)")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(color)
            Text(label)
                .font(.system(size: 12))
                .foregroundStyle(Color("TextSecondary"))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(color.opacity(0.1))
        .cornerRadius(8)
    }
}

// MARK: - Eligible List

struct EligibleListView: View {
    let assets: [AssetCandidate]

    var body: some View {
        if assets.isEmpty {
            EmptyStateView(
                icon: "checkmark.circle",
                title: "No Eligible Videos",
                message: "No videos match your current filter criteria"
            )
        } else {
            ScrollView {
                LazyVStack(spacing: 1) {
                    // Header row
                    HStack(spacing: 0) {
                        Text("FILE NAME")
                            .frame(width: 280, alignment: .leading)
                        Text("ORIGINAL")
                            .frame(width: 100, alignment: .trailing)
                        Text("AFTER")
                            .frame(width: 100, alignment: .trailing)
                        Text("SAVINGS")
                            .frame(width: 120, alignment: .trailing)
                        Text("REDUCTION")
                            .frame(width: 100, alignment: .trailing)
                    }
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Color("TextTertiary"))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(Color("Surface"))

                    ForEach(assets) { asset in
                        EligibleRowView(asset: asset)
                    }
                }
            }
        }
    }
}

struct EligibleRowView: View {
    let asset: AssetCandidate

    var body: some View {
        HStack(spacing: 0) {
            // File name with icon
            HStack(spacing: 8) {
                Image(systemName: "film")
                    .font(.system(size: 14))
                    .foregroundStyle(Color("Accent"))

                Text(asset.originalFileName)
                    .font(.system(size: 13))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .frame(width: 280, alignment: .leading)

            // Original size
            Text(FormatHelpers.formatBytes(asset.originalSize))
                .font(.system(size: 13, design: .monospaced))
                .foregroundStyle(Color("TextSecondary"))
                .frame(width: 100, alignment: .trailing)

            // After size
            Text(FormatHelpers.formatBytes(asset.transcodeSize))
                .font(.system(size: 13, design: .monospaced))
                .foregroundStyle(Color("Success"))
                .frame(width: 100, alignment: .trailing)

            // Savings
            Text(FormatHelpers.formatBytes(asset.savings))
                .font(.system(size: 13, weight: .medium, design: .monospaced))
                .foregroundStyle(Color("Success"))
                .frame(width: 120, alignment: .trailing)

            // Percentage
            Text(String(format: "%.0f%%", asset.savingsPercent))
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(percentColor(asset.savingsPercent))
                .frame(width: 100, alignment: .trailing)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Color("Surface"))
    }

    func percentColor(_ percent: Double) -> Color {
        if percent >= 70 { return Color("Success") }
        if percent >= 40 { return Color("Accent") }
        return Color("Warning")
    }
}

// MARK: - Skipped List

struct SkippedListView: View {
    let assets: [SkippedAsset]

    var body: some View {
        if assets.isEmpty {
            EmptyStateView(
                icon: "tray",
                title: "No Skipped Videos",
                message: "All videos are eligible for processing"
            )
        } else {
            ScrollView {
                LazyVStack(spacing: 1) {
                    // Header row
                    HStack(spacing: 0) {
                        Text("FILE NAME")
                            .frame(width: 250, alignment: .leading)
                        Text("ORIGINAL")
                            .frame(width: 100, alignment: .trailing)
                        Text("TRANSCODE")
                            .frame(width: 100, alignment: .trailing)
                        Text("REASON")
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.leading, 20)
                    }
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Color("TextTertiary"))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(Color("Surface"))

                    ForEach(assets) { asset in
                        SkippedRowView(asset: asset)
                    }
                }
            }
        }
    }
}

struct SkippedRowView: View {
    let asset: SkippedAsset

    var body: some View {
        HStack(spacing: 0) {
            // File name with icon
            HStack(spacing: 8) {
                Image(systemName: "film")
                    .font(.system(size: 14))
                    .foregroundStyle(Color("TextTertiary"))

                Text(asset.fileName)
                    .font(.system(size: 13))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .frame(width: 250, alignment: .leading)

            // Original size
            Text(asset.originalSize > 0 ? FormatHelpers.formatBytes(asset.originalSize) : "-")
                .font(.system(size: 13, design: .monospaced))
                .foregroundStyle(Color("TextSecondary"))
                .frame(width: 100, alignment: .trailing)

            // Transcode size
            Text(asset.transcodeSize > 0 ? FormatHelpers.formatBytes(asset.transcodeSize) : "-")
                .font(.system(size: 13, design: .monospaced))
                .foregroundStyle(Color("TextSecondary"))
                .frame(width: 100, alignment: .trailing)

            // Reason with icon
            HStack(spacing: 6) {
                Image(systemName: reasonIcon(asset.reason))
                    .font(.system(size: 12))
                    .foregroundStyle(reasonColor(asset.reason))

                Text(asset.reason.displayText)
                    .font(.system(size: 12))
                    .foregroundStyle(Color("TextSecondary"))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 20)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Color("Surface"))
    }

    func reasonIcon(_ reason: SkipReason) -> String {
        switch reason {
        case .noTranscode: return "film.stack"
        case .belowSavingsThreshold, .belowPercentThreshold: return "arrow.down.right"
        case .exceedsMaxSize: return "arrow.up.right"
        case .motionPhoto: return "livephoto"
        case .alreadyProcessed: return "checkmark.circle"
        case .error: return "exclamationmark.triangle"
        }
    }

    func reasonColor(_ reason: SkipReason) -> Color {
        switch reason {
        case .noTranscode: return Color("Info")
        case .belowSavingsThreshold, .belowPercentThreshold: return Color("Warning")
        case .exceedsMaxSize: return Color("Warning")
        case .motionPhoto: return Color("Info")
        case .alreadyProcessed: return Color("Success")
        case .error: return Color("Danger")
        }
    }
}

#Preview {
    ScanResultsView(
        result: DiscoveryResult(
            eligible: [
                AssetCandidate(id: "1", originalFileName: "video1.mov", originalPath: "/path", originalMimeType: "video/quicktime", originalSize: 500_000_000, transcodeSize: 100_000_000, savings: 400_000_000, savingsPercent: 80, duration: "00:01:30", createdAt: Date()),
                AssetCandidate(id: "2", originalFileName: "video2.mp4", originalPath: "/path", originalMimeType: "video/mp4", originalSize: 200_000_000, transcodeSize: 80_000_000, savings: 120_000_000, savingsPercent: 60, duration: "00:00:45", createdAt: Date())
            ],
            skipped: [
                SkippedAsset(id: "3", fileName: "small_video.mov", originalSize: 10_000_000, transcodeSize: 8_000_000, reason: .belowSavingsThreshold(savings: 2_000_000, minRequired: 10_000_000))
            ],
            motionPhotosSkipped: 0,
            belowThresholdSkipped: 1,
            alreadyProcessed: 0,
            totalOriginalBytes: 700_000_000,
            totalTranscodeBytes: 180_000_000,
            potentialSavings: 520_000_000
        ),
        isPresented: .constant(true)
    )
}
