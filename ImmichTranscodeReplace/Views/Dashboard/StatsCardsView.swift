import SwiftUI

struct StatsCardsView: View {
    let stats: SessionStats
    let discoveryResult: DiscoveryResult?
    let isProcessing: Bool

    var body: some View {
        LazyVGrid(columns: [
            GridItem(.flexible(), spacing: 16),
            GridItem(.flexible(), spacing: 16),
            GridItem(.flexible(), spacing: 16),
            GridItem(.flexible(), spacing: 16)
        ], spacing: 16) {
            // Eligible Videos
            MetricCardView(
                title: "ELIGIBLE",
                value: "\(discoveryResult?.eligible.count ?? 0)",
                subtitle: "videos with transcodes",
                accentColor: Color("Accent")
            )

            // Processed
            MetricCardView(
                title: "PROCESSED",
                value: "\(stats.processed)",
                subtitle: stats.totalEligible > 0 ? "of \(stats.totalEligible)" : nil,
                progress: stats.progressPercent / 100,
                accentColor: Color("Accent")
            )

            // Space Saved / Potential Savings
            if isProcessing || stats.bytesSaved > 0 {
                // During/after processing, show actual bytes saved
                MetricCardView(
                    title: "SPACE SAVED",
                    value: FormatHelpers.formatBytesDecimal(stats.bytesSaved),
                    subtitle: stats.potentialSavings > 0 ? "of \(FormatHelpers.formatBytesDecimal(stats.potentialSavings)) potential" : nil,
                    accentColor: Color("Success")
                )
            } else {
                // Before processing, show potential savings from scan
                MetricCardView(
                    title: "POTENTIAL SAVINGS",
                    value: FormatHelpers.formatBytesDecimal(discoveryResult?.potentialSavings ?? 0),
                    subtitle: discoveryResult != nil ? "from \(discoveryResult!.eligible.count) videos" : nil,
                    accentColor: Color("Success")
                )
            }

            // Processing Rate
            if isProcessing && stats.assetsPerMinute > 0 {
                MetricCardView(
                    title: "RATE",
                    value: FormatHelpers.formatDecimal(stats.assetsPerMinute),
                    subtitle: "assets per minute",
                    accentColor: Color("Info")
                )
            } else {
                MetricCardView(
                    title: "RATE",
                    value: "—",
                    subtitle: "assets per minute",
                    accentColor: Color("TextTertiary")
                )
            }

            // Success Count (shown during/after processing)
            if stats.succeeded > 0 || isProcessing {
                MetricCardView(
                    title: "SUCCESS",
                    value: "\(stats.succeeded)",
                    subtitle: "verified replacements",
                    accentColor: Color("Success")
                )
            }

            // Failed Count (only shown if > 0)
            if stats.failed > 0 {
                MetricCardView(
                    title: "FAILED",
                    value: "\(stats.failed)",
                    subtitle: "will retry",
                    accentColor: Color("Danger")
                )
            }

            // Skipped Count (only shown if > 0)
            if stats.skipped > 0 {
                MetricCardView(
                    title: "SKIPPED",
                    value: "\(stats.skipped)",
                    subtitle: "below threshold",
                    accentColor: Color("Warning")
                )
            }
        }
    }
}

#Preview {
    StatsCardsView(
        stats: SessionStats(
            totalEligible: 512,
            processed: 234,
            succeeded: 230,
            failed: 2,
            skipped: 2,
            bytesSaved: 46_170_898_432,
            potentialSavings: 97_895_866_368
        ),
        discoveryResult: nil,
        isProcessing: true
    )
    .padding()
    .background(Color("Background"))
}
