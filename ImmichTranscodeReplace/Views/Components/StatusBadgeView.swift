import SwiftUI

struct StatusBadgeView: View {
    let text: String
    let color: Color

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(color.opacity(0.15))
            .clipShape(Capsule())
    }
}

// Convenience initializers for common statuses
extension StatusBadgeView {
    static func connected() -> StatusBadgeView {
        StatusBadgeView(text: "Connected", color: Color("Success"))
    }

    static func disconnected() -> StatusBadgeView {
        StatusBadgeView(text: "Disconnected", color: Color("Danger"))
    }

    static func processing() -> StatusBadgeView {
        StatusBadgeView(text: "Processing", color: Color("Accent"))
    }

    static func paused() -> StatusBadgeView {
        StatusBadgeView(text: "Paused", color: Color("Warning"))
    }

    static func completed() -> StatusBadgeView {
        StatusBadgeView(text: "Completed", color: Color("Success"))
    }

    static func failed() -> StatusBadgeView {
        StatusBadgeView(text: "Failed", color: Color("Danger"))
    }

    static func idle() -> StatusBadgeView {
        StatusBadgeView(text: "Idle", color: Color("TextTertiary"))
    }
}

#Preview {
    VStack(spacing: 12) {
        StatusBadgeView.connected()
        StatusBadgeView.disconnected()
        StatusBadgeView.processing()
        StatusBadgeView.paused()
        StatusBadgeView.completed()
        StatusBadgeView.failed()
        StatusBadgeView.idle()
        StatusBadgeView(text: "Custom", color: Color.purple)
    }
    .padding()
    .background(Color("Background"))
}
