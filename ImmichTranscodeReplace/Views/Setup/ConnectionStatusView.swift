import SwiftUI

struct ConnectionStatusView: View {
    let checks: [ConnectionCheck]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("CONNECTION STATUS")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color("TextSecondary"))
                .tracking(0.5)

            VStack(alignment: .leading, spacing: 6) {
                ForEach(checks) { check in
                    ConnectionCheckRow(check: check)
                }
            }
            .padding(12)
            .background(Color("SurfaceElevated"))
            .cornerRadius(8)
        }
    }
}

struct ConnectionCheckRow: View {
    let check: ConnectionCheck

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: check.status.icon)
                .font(.system(size: 14))
                .foregroundStyle(Color(check.status.color))
                .frame(width: 20)

            Text(check.name)
                .font(.system(size: 13))
                .foregroundStyle(Color("TextPrimary"))

            Spacer()

            if let detail = check.detail {
                Text(detail)
                    .font(.system(size: 12))
                    .foregroundStyle(Color("TextSecondary"))
                    .lineLimit(1)
            }
        }
    }
}

#Preview {
    ConnectionStatusView(checks: [
        ConnectionCheck(name: "Server reachable", status: .success, detail: "Server responded"),
        ConnectionCheck(name: "API key valid", status: .success, detail: "Authenticated"),
        ConnectionCheck(name: "Permissions", status: .success, detail: "read, replace, download"),
        ConnectionCheck(name: "Server version", status: .success, detail: "v1.142.1"),
        ConnectionCheck(name: "Replace endpoint", status: .warning, detail: "Deprecated but functional")
    ])
    .padding()
    .background(Color("Background"))
}
