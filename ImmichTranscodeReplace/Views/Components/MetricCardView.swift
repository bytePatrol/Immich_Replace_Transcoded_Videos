import SwiftUI

struct MetricCardView: View {
    let title: String
    let value: String
    var subtitle: String? = nil
    var progress: Double? = nil
    var accentColor: Color = Color("Accent")

    @State private var animatedValue: String = ""
    @State private var isHovered: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Title
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color("TextSecondary"))
                .tracking(0.5)

            // Value
            Text(value)
                .font(.system(size: 28, weight: .bold, design: .rounded))
                .foregroundStyle(Color("TextPrimary"))
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            // Subtitle or Progress
            if let progress = progress {
                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(Color("ProgressTrack"))
                            .frame(height: 4)

                        RoundedRectangle(cornerRadius: 2)
                            .fill(accentColor)
                            .frame(width: geometry.size.width * progress, height: 4)
                    }
                }
                .frame(height: 4)
            }

            if let subtitle = subtitle {
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(Color("TextTertiary"))
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(isHovered ? Color("SurfaceElevated") : Color("Surface"))
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color("Border"), lineWidth: 1)
        )
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.15)) {
                isHovered = hovering
            }
        }
    }
}

#Preview {
    HStack(spacing: 16) {
        MetricCardView(
            title: "ELIGIBLE",
            value: "512",
            subtitle: "videos with transcodes",
            accentColor: Color("Accent")
        )

        MetricCardView(
            title: "PROCESSED",
            value: "234",
            subtitle: "of 512",
            progress: 0.457,
            accentColor: Color("Accent")
        )

        MetricCardView(
            title: "SPACE SAVED",
            value: "42.9 GB",
            subtitle: "of 91.2 GB potential",
            accentColor: Color("Success")
        )
    }
    .padding()
    .background(Color("Background"))
}
