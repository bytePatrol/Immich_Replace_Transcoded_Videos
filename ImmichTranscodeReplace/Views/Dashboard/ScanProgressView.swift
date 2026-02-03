import SwiftUI

struct ScanProgressView: View {
    let progress: DiscoveryProgress?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                SectionHeader(title: "SCANNING")
                Spacer()

                // Spinning indicator
                ProgressView()
                    .scaleEffect(0.8)
                    .progressViewStyle(CircularProgressViewStyle(tint: Color("Accent")))
            }

            VStack(alignment: .leading, spacing: 12) {
                // Phase indicator
                HStack(spacing: 8) {
                    Image(systemName: phaseIcon)
                        .foregroundStyle(Color("Accent"))
                        .font(.system(size: 14))

                    Text(phaseText)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(Color("TextPrimary"))
                }

                // Progress bar
                if let progress = progress {
                    VStack(alignment: .leading, spacing: 6) {
                        GeometryReader { geometry in
                            ZStack(alignment: .leading) {
                                // Background
                                RoundedRectangle(cornerRadius: 4)
                                    .fill(Color("Border"))
                                    .frame(height: 8)

                                // Progress fill
                                RoundedRectangle(cornerRadius: 4)
                                    .fill(Color("Accent"))
                                    .frame(width: geometry.size.width * progressPercent, height: 8)
                                    .animation(.easeInOut(duration: 0.3), value: progressPercent)
                            }
                        }
                        .frame(height: 8)

                        // Stats row
                        HStack {
                            // Videos scanned
                            Label("\(progress.assetsScanned) scanned", systemImage: "film")
                                .font(.system(size: 12))
                                .foregroundStyle(Color("TextSecondary"))

                            Spacer()

                            // Eligible found
                            Label("\(progress.eligibleFound) eligible", systemImage: "checkmark.circle")
                                .font(.system(size: 12))
                                .foregroundStyle(Color("Success"))

                            Spacer()

                            // Progress percentage
                            if let totalPages = progress.totalPages, totalPages > 0 {
                                Text("Page \(progress.currentPage) of \(totalPages)")
                                    .font(.system(size: 12))
                                    .foregroundStyle(Color("TextTertiary"))
                            }
                        }
                    }
                }

                // Status message
                if let message = progress?.message {
                    Text(message)
                        .font(.system(size: 12))
                        .foregroundStyle(Color("TextTertiary"))
                        .lineLimit(1)
                }
            }
        }
        .padding(20)
        .background(Color("Accent").opacity(0.05))
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color("Accent").opacity(0.3), lineWidth: 1)
        )
    }

    private var phaseIcon: String {
        guard let progress = progress else { return "magnifyingglass" }
        switch progress.phase {
        case .starting: return "play.circle"
        case .fetchingAssets: return "arrow.down.circle"
        case .analyzingAssets: return "eye.circle"
        case .calculatingSizes: return "chart.bar.doc.horizontal"
        case .complete: return "checkmark.circle"
        }
    }

    private var phaseText: String {
        guard let progress = progress else { return "Initializing scan..." }
        switch progress.phase {
        case .starting: return "Starting scan..."
        case .fetchingAssets: return "Fetching videos from server..."
        case .analyzingAssets: return "Analyzing video metadata..."
        case .calculatingSizes: return "Calculating file sizes..."
        case .complete: return "Scan complete"
        }
    }

    private var progressPercent: Double {
        guard let progress = progress else { return 0 }

        switch progress.phase {
        case .starting:
            return 0.05
        case .fetchingAssets:
            if let totalPages = progress.totalPages, totalPages > 0 {
                // Fetching is 0-30% of total progress
                return 0.05 + (Double(progress.currentPage) / Double(totalPages)) * 0.25
            }
            return 0.15
        case .analyzingAssets:
            return 0.35
        case .calculatingSizes:
            if let totalPages = progress.totalPages, totalPages > 0 {
                // Calculating is 35-95% of total progress
                return 0.35 + (Double(progress.assetsScanned) / Double(totalPages)) * 0.60
            }
            return 0.65
        case .complete:
            return 1.0
        }
    }
}

#Preview {
    VStack(spacing: 20) {
        ScanProgressView(progress: nil)

        ScanProgressView(progress: DiscoveryProgress(
            phase: .fetchingAssets,
            currentPage: 2,
            totalPages: 5,
            assetsScanned: 200,
            eligibleFound: 45,
            message: "Fetching page 2 of 5..."
        ))

        ScanProgressView(progress: DiscoveryProgress(
            phase: .calculatingSizes,
            currentPage: 150,
            totalPages: 300,
            assetsScanned: 150,
            eligibleFound: 89,
            message: "Analyzing 150 of 300..."
        ))
    }
    .padding()
    .background(Color("Background"))
}
