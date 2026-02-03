import SwiftUI

struct CurrentAssetView: View {
    let asset: CurrentAssetInfo

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SectionHeader(title: "CURRENT ASSET")

            HStack(spacing: 20) {
                // File Icon
                ZStack {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color("Accent").opacity(0.1))
                        .frame(width: 48, height: 48)

                    Image(systemName: "film")
                        .font(.system(size: 20))
                        .foregroundStyle(Color("Accent"))
                }

                // File Info
                VStack(alignment: .leading, spacing: 4) {
                    Text(asset.fileName)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(Color("TextPrimary"))
                        .lineLimit(1)

                    HStack(spacing: 8) {
                        Text(FormatHelpers.formatBytes(asset.originalSize))
                            .foregroundStyle(Color("TextSecondary"))

                        Image(systemName: "arrow.right")
                            .font(.system(size: 10))
                            .foregroundStyle(Color("TextTertiary"))

                        Text(FormatHelpers.formatBytes(asset.transcodeSize))
                            .foregroundStyle(Color("Success"))

                        Text("(saving \(FormatHelpers.formatPercent(asset.savingsPercent)))")
                            .foregroundStyle(Color("Success"))
                    }
                    .font(.system(size: 12))
                }

                Spacer()

                // Step Badge
                StatusBadgeView(
                    text: asset.step.description,
                    color: stepColor(for: asset.step)
                )
            }

            // Progress Bar
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(asset.step.description)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color("TextSecondary"))

                    Spacer()

                    Text(FormatHelpers.formatPercent(asset.progress * 100))
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(Color("TextSecondary"))

                    if let speed = asset.transferSpeed, speed > 0 {
                        Text(FormatHelpers.formatTransferSpeed(speed))
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(Color("TextTertiary"))
                    }
                }

                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        // Track
                        RoundedRectangle(cornerRadius: 3)
                            .fill(Color("ProgressTrack"))
                            .frame(height: 6)

                        // Progress
                        RoundedRectangle(cornerRadius: 3)
                            .fill(
                                LinearGradient(
                                    colors: [Color("Accent"), Color.purple],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: geometry.size.width * asset.progress, height: 6)
                            .animation(.spring(response: 0.3), value: asset.progress)
                    }
                }
                .frame(height: 6)
            }
        }
        .padding(20)
        .background(Color("Surface"))
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color("Border"), lineWidth: 1)
        )
    }

    private func stepColor(for step: ProcessingStep) -> Color {
        switch step {
        case .verifying: return Color("Info")
        case .backingUp: return Color("Warning")
        case .downloading: return Color("Accent")
        case .uploading: return Color("Accent")
        case .finalizing: return Color("Success")
        }
    }
}

#Preview {
    CurrentAssetView(asset: CurrentAssetInfo(
        id: "test-id",
        fileName: "Beach_Vacation_2025.MOV",
        originalSize: 209_715_200,
        transcodeSize: 14_023_680,
        step: .uploading,
        progress: 0.782,
        transferSpeed: 4_400_000
    ))
    .padding()
    .background(Color("Background"))
}
