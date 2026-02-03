import SwiftUI

struct ProgressRingView: View {
    let progress: Double
    let isProcessing: Bool

    @State private var animatedProgress: Double = 0
    @State private var rotationAngle: Double = 0
    @State private var displayedPercent: Int = 0

    private let ringDiameter: CGFloat = 120
    private let strokeWidth: CGFloat = 8

    var body: some View {
        ZStack {
            // Track
            Circle()
                .stroke(Color("ProgressTrack"), lineWidth: strokeWidth)
                .frame(width: ringDiameter, height: ringDiameter)

            // Progress
            Circle()
                .trim(from: 0, to: animatedProgress)
                .stroke(
                    AngularGradient(
                        gradient: Gradient(colors: [Color("Accent"), Color.purple]),
                        center: .center,
                        startAngle: .degrees(-90),
                        endAngle: .degrees(270)
                    ),
                    style: StrokeStyle(lineWidth: strokeWidth, lineCap: .round)
                )
                .frame(width: ringDiameter, height: ringDiameter)
                .rotationEffect(.degrees(-90))

            // Shimmer overlay (while processing)
            if isProcessing {
                Circle()
                    .trim(from: 0, to: 0.1)
                    .stroke(
                        Color.white.opacity(0.3),
                        style: StrokeStyle(lineWidth: strokeWidth, lineCap: .round)
                    )
                    .frame(width: ringDiameter, height: ringDiameter)
                    .rotationEffect(.degrees(rotationAngle - 90))
            }

            // Center Text
            VStack(spacing: 2) {
                Text("\(displayedPercent)")
                    .font(.system(size: 36, weight: .bold, design: .rounded))
                    .foregroundStyle(Color("TextPrimary"))
                    .contentTransition(.numericText())

                Text("%")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Color("TextSecondary"))
            }
        }
        .onChange(of: progress) { _, newValue in
            // Only animate forward, never backwards (prevents erratic behavior)
            let targetProgress = max(animatedProgress, min(newValue, 1.0))
            withAnimation(.easeOut(duration: 0.3)) {
                animatedProgress = targetProgress
            }
            // Update text with animation
            withAnimation(.easeInOut(duration: 0.2)) {
                displayedPercent = Int(newValue * 100)
            }
        }
        .onAppear {
            animatedProgress = progress
            displayedPercent = Int(progress * 100)

            // Start shimmer animation if processing
            if isProcessing {
                withAnimation(.linear(duration: 2).repeatForever(autoreverses: false)) {
                    rotationAngle = 360
                }
            }
        }
        .onChange(of: isProcessing) { _, newValue in
            if newValue {
                // Reset progress when starting new processing
                animatedProgress = progress
                displayedPercent = Int(progress * 100)
                withAnimation(.linear(duration: 2).repeatForever(autoreverses: false)) {
                    rotationAngle = 360
                }
            } else {
                rotationAngle = 0
            }
        }
    }
}

#Preview {
    VStack(spacing: 40) {
        ProgressRingView(progress: 0.457, isProcessing: true)
        ProgressRingView(progress: 0.75, isProcessing: false)
        ProgressRingView(progress: 1.0, isProcessing: false)
    }
    .padding()
    .background(Color("Background"))
}
