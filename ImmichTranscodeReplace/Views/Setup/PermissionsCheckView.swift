import SwiftUI

struct PermissionsCheckView: View {
    let permissions: PermissionSet

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("API PERMISSIONS")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color("TextSecondary"))
                .tracking(0.5)

            VStack(alignment: .leading, spacing: 6) {
                PermissionRow(name: "asset.read", granted: permissions.canRead)
                PermissionRow(name: "asset.replace", granted: permissions.canReplace)
                PermissionRow(name: "asset.download", granted: permissions.canDownload)
            }
            .padding(12)
            .background(Color("SurfaceElevated"))
            .cornerRadius(8)

            if !permissions.allPermissionsGranted {
                HStack {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(Color("Warning"))
                    Text("Some permissions are missing. The app may not function correctly.")
                        .font(.system(size: 12))
                        .foregroundStyle(Color("Warning"))
                }
                .padding(.top, 4)
            }
        }
    }
}

struct PermissionRow: View {
    let name: String
    let granted: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: granted ? "checkmark.circle.fill" : "xmark.circle.fill")
                .font(.system(size: 14))
                .foregroundStyle(granted ? Color("Success") : Color("Danger"))
                .frame(width: 20)

            Text(name)
                .font(.system(size: 13, design: .monospaced))
                .foregroundStyle(Color("TextPrimary"))

            Spacer()

            Text(granted ? "Granted" : "Missing")
                .font(.system(size: 12))
                .foregroundStyle(granted ? Color("Success") : Color("Danger"))
        }
    }
}

#Preview {
    PermissionsCheckView(permissions: PermissionSet(canRead: true, canReplace: true, canDownload: false))
        .padding()
        .background(Color("Background"))
}
