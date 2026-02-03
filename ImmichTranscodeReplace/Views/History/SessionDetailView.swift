import SwiftUI

struct SessionDetailView: View {
    let session: SessionState

    @State private var showUndoConfirmation = false
    @State private var selectedAssetFilter: AssetFilterOption = .all

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                // Header
                SessionDetailHeader(session: session)

                // Stats Cards
                SessionDetailStats(stats: session.stats)

                // Asset Table
                SessionAssetTable(
                    assets: filteredAssets,
                    filter: $selectedAssetFilter
                )

                // Actions
                SessionDetailActions(
                    session: session,
                    onUndo: { showUndoConfirmation = true },
                    onExport: { exportReport() }
                )
            }
            .padding(16)
        }
        .background(Color("Background"))
        .alert("Undo Session?", isPresented: $showUndoConfirmation) {
            Button("Cancel", role: .cancel) { }
            Button("Undo", role: .destructive) {
                // TODO: Implement undo
            }
        } message: {
            Text("This will re-upload the original files for all successfully replaced assets. Backups must exist. This action cannot be undone.")
        }
    }

    private var filteredAssets: [AssetState] {
        let assets = Array(session.assets.values)
        switch selectedAssetFilter {
        case .all: return assets
        case .succeeded: return assets.filter { $0.status == .succeeded }
        case .failed: return assets.filter { $0.status == .failed }
        case .skipped: return assets.filter { $0.status == .skipped }
        }
    }

    private func exportReport() {
        let generator = ReportGenerator()
        let markdown = generator.generateMarkdown(session: session)

        let panel = NSSavePanel()
        panel.nameFieldStringValue = "session-\(session.sessionID).md"
        panel.allowedContentTypes = [.plainText]

        panel.begin { response in
            if response == .OK, let url = panel.url {
                try? markdown.write(to: url, atomically: true, encoding: .utf8)
            }
        }
    }
}

struct SessionDetailHeader: View {
    let session: SessionState

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(FormatHelpers.formatDate(session.createdAt))
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color("TextPrimary"))

                Text("Session: \(session.sessionID)")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(Color("TextTertiary"))
            }

            Spacer()

            SessionStatusBadge(status: session.status)
        }
    }
}

struct SessionDetailStats: View {
    let stats: SessionStats

    private let columns = [
        GridItem(.adaptive(minimum: 90, maximum: 140), spacing: 8)
    ]

    var body: some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: 8) {
            StatCard(title: "Processed", value: "\(stats.processed)", subtitle: "of \(stats.totalEligible)")
            StatCard(title: "Succeeded", value: "\(stats.succeeded)", color: Color("Success"))
            StatCard(title: "Failed", value: "\(stats.failed)", color: stats.failed > 0 ? Color("Danger") : Color("TextTertiary"))
            StatCard(title: "Skipped", value: "\(stats.skipped)", color: stats.skipped > 0 ? Color("Warning") : Color("TextTertiary"))
            StatCard(title: "Space Saved", value: FormatHelpers.formatBytesDecimal(stats.bytesSaved), color: Color("Success"))
            StatCard(title: "Duration", value: FormatHelpers.formatDuration(stats.elapsedSeconds))
        }
    }
}

struct StatCard: View {
    let title: String
    let value: String
    var subtitle: String? = nil
    var color: Color = Color("TextPrimary")

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title.uppercased())
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(Color("TextTertiary"))
                .tracking(0.3)

            Text(value)
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            if let subtitle = subtitle {
                Text(subtitle)
                    .font(.system(size: 9))
                    .foregroundStyle(Color("TextTertiary"))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .background(Color("Surface"))
        .cornerRadius(6)
    }
}

struct SessionAssetTable: View {
    let assets: [AssetState]
    @Binding var filter: AssetFilterOption

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("ASSETS")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Color("TextSecondary"))
                    .tracking(0.3)

                Spacer()

                HStack(spacing: 4) {
                    Text("Filter")
                        .font(.system(size: 10))
                        .foregroundStyle(Color("TextTertiary"))
                    Picker("", selection: $filter) {
                        Text("All").tag(AssetFilterOption.all)
                        Text("Succeeded").tag(AssetFilterOption.succeeded)
                        Text("Failed").tag(AssetFilterOption.failed)
                        Text("Skipped").tag(AssetFilterOption.skipped)
                    }
                    .pickerStyle(.segmented)
                    .frame(maxWidth: 220)
                }
            }

            if assets.isEmpty {
                Text("No assets match the filter")
                    .font(.system(size: 12))
                    .foregroundStyle(Color("TextTertiary"))
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(24)
            } else {
                ForEach(assets) { asset in
                    AssetRow(asset: asset)
                }
            }
        }
        .padding(12)
        .background(Color("Surface"))
        .cornerRadius(10)
    }
}

struct AssetRow: View {
    let asset: AssetState

    var body: some View {
        HStack(spacing: 8) {
            StatusIcon(status: asset.status)
                .frame(width: 20)

            VStack(alignment: .leading, spacing: 2) {
                Text(asset.originalFileName)
                    .font(.system(size: 12))
                    .foregroundStyle(Color("TextPrimary"))
                    .lineLimit(1)
                    .truncationMode(.middle)

                Text(asset.assetID.prefix(20) + "...")
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(Color("TextTertiary"))
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            Text("\(FormatHelpers.formatBytes(asset.originalSize)) → \(FormatHelpers.formatBytes(asset.transcodeSize))")
                .font(.system(size: 10))
                .foregroundStyle(Color("TextSecondary"))
                .fixedSize()
        }
        .padding(.vertical, 4)
    }
}

struct StatusIcon: View {
    let status: AssetStatus

    var body: some View {
        Image(systemName: iconName)
            .font(.system(size: 14))
            .foregroundStyle(iconColor)
    }

    private var iconName: String {
        switch status {
        case .pending: return "circle"
        case .inProgress: return "arrow.circlepath"
        case .succeeded: return "checkmark.circle.fill"
        case .failed: return "xmark.circle.fill"
        case .skipped: return "minus.circle.fill"
        case .undone: return "arrow.uturn.backward.circle.fill"
        }
    }

    private var iconColor: Color {
        switch status {
        case .pending: return Color("TextTertiary")
        case .inProgress: return Color("Accent")
        case .succeeded: return Color("Success")
        case .failed: return Color("Danger")
        case .skipped: return Color("Warning")
        case .undone: return Color("Info")
        }
    }
}

struct SessionDetailActions: View {
    let session: SessionState
    let onUndo: () -> Void
    let onExport: () -> Void

    var body: some View {
        HStack(spacing: 16) {
            Button {
                onExport()
            } label: {
                Label("Export Report", systemImage: "square.and.arrow.up")
            }
            .buttonStyle(.bordered)

            Spacer()

            if session.status == .completed || session.status == .cancelled {
                Button(role: .destructive) {
                    onUndo()
                } label: {
                    Label("Undo Session", systemImage: "arrow.uturn.backward")
                }
                .buttonStyle(.bordered)
            }
        }
    }
}

enum AssetFilterOption {
    case all, succeeded, failed, skipped
}

#Preview {
    SessionDetailView(session: SessionState(
        sessionID: "20260202-143052",
        serverURL: "http://192.168.1.20:2283",
        serverVersion: "v1.142.1"
    ))
}
