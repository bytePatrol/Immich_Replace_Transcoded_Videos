import SwiftUI
import Charts

struct SavingsChartView: View {
    let potentialSavings: Int64
    var savingsData: [SavingsDataPoint] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if savingsData.isEmpty {
                // Projected savings view (before processing)
                ProjectedSavingsView(potentialSavings: potentialSavings)
            } else {
                // Live chart during processing
                LiveSavingsChart(data: savingsData)
            }
        }
        .frame(height: 180)
    }
}

struct ProjectedSavingsView: View {
    let potentialSavings: Int64

    var body: some View {
        VStack(spacing: 16) {
            Text("Potential Savings")
                .font(.system(size: 13))
                .foregroundStyle(Color("TextSecondary"))

            Text(FormatHelpers.formatBytesDecimal(potentialSavings, decimals: 1))
                .font(.system(size: 32, weight: .bold, design: .rounded))
                .foregroundStyle(Color("Success"))

            // Visual bar
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    // Background
                    RoundedRectangle(cornerRadius: 6)
                        .fill(Color("ProgressTrack"))
                        .frame(height: 12)

                    // Filled bar with gradient
                    RoundedRectangle(cornerRadius: 6)
                        .fill(
                            LinearGradient(
                                colors: [Color("Success").opacity(0.7), Color("Success")],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: geometry.size.width * 0.7, height: 12)
                }
            }
            .frame(height: 12)

            Text("Based on scan results")
                .font(.system(size: 11))
                .foregroundStyle(Color("TextTertiary"))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct LiveSavingsChart: View {
    let data: [SavingsDataPoint]

    var body: some View {
        Chart(data) { point in
            AreaMark(
                x: .value("Time", point.timestamp),
                y: .value("Savings", point.savingsGB)
            )
            .foregroundStyle(
                LinearGradient(
                    colors: [Color("Success").opacity(0.3), Color("Success").opacity(0.1)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )

            LineMark(
                x: .value("Time", point.timestamp),
                y: .value("Savings", point.savingsGB)
            )
            .foregroundStyle(Color("Success"))
            .lineStyle(StrokeStyle(lineWidth: 2))
        }
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 5)) { _ in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [2, 2]))
                    .foregroundStyle(Color("Border"))
            }
        }
        .chartYAxis {
            AxisMarks { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [2, 2]))
                    .foregroundStyle(Color("Border"))
                AxisValueLabel {
                    if let gb = value.as(Double.self) {
                        Text("\(String(format: "%.1f", gb)) GB")
                            .font(.system(size: 10))
                            .foregroundStyle(Color("TextTertiary"))
                    }
                }
            }
        }
    }
}

#Preview {
    VStack {
        SavingsChartView(potentialSavings: 91_234_567_890)

        SavingsChartView(
            potentialSavings: 91_234_567_890,
            savingsData: [
                SavingsDataPoint(timestamp: Date().addingTimeInterval(-300), cumulativeSavings: 1_000_000_000, assetsProcessed: 10),
                SavingsDataPoint(timestamp: Date().addingTimeInterval(-240), cumulativeSavings: 5_000_000_000, assetsProcessed: 50),
                SavingsDataPoint(timestamp: Date().addingTimeInterval(-180), cumulativeSavings: 15_000_000_000, assetsProcessed: 100),
                SavingsDataPoint(timestamp: Date().addingTimeInterval(-120), cumulativeSavings: 30_000_000_000, assetsProcessed: 200),
                SavingsDataPoint(timestamp: Date(), cumulativeSavings: 45_000_000_000, assetsProcessed: 300)
            ]
        )
    }
    .padding()
    .background(Color("Background"))
}
