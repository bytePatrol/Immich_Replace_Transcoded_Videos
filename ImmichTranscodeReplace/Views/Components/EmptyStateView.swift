import SwiftUI

struct EmptyStateView: View {
    let icon: String
    let title: String
    let message: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: icon)
                .font(.system(size: 48))
                .foregroundStyle(Color("TextTertiary"))

            VStack(spacing: 8) {
                Text(title)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Color("TextPrimary"))

                Text(message)
                    .font(.system(size: 14))
                    .foregroundStyle(Color("TextSecondary"))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 300)
            }

            if let actionTitle = actionTitle, let action = action {
                Button(action: action) {
                    Text(actionTitle)
                        .font(.system(size: 14, weight: .medium))
                }
                .buttonStyle(.borderedProminent)
                .padding(.top, 8)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(40)
    }
}

#Preview {
    VStack {
        EmptyStateView(
            icon: "film.stack",
            title: "No Videos Found",
            message: "Connect to your Immich server and scan for transcoded videos to get started.",
            actionTitle: "Scan Now",
            action: {}
        )

        Divider()

        EmptyStateView(
            icon: "clock",
            title: "No History Yet",
            message: "Your processing sessions will appear here."
        )
    }
    .background(Color("Background"))
}
