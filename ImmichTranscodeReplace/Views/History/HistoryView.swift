import SwiftUI

struct HistoryView: View {
    @EnvironmentObject var appState: AppState
    @StateObject private var viewModel: HistoryViewModel

    init() {
        // This will be replaced with actual StateManager in onAppear
        _viewModel = StateObject(wrappedValue: HistoryViewModel(stateManager: StateManager()))
    }

    var body: some View {
        HStack(spacing: 0) {
            // Session List
            Group {
                if viewModel.isLoading {
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if viewModel.sessions.isEmpty {
                    EmptyStateView(
                        icon: "clock",
                        title: "No History Yet",
                        message: "Your processing sessions will appear here after you start processing."
                    )
                } else {
                    List(viewModel.sessions, id: \.sessionID, selection: Binding(
                        get: { viewModel.selectedSession?.sessionID },
                        set: { id in
                            if let id = id {
                                viewModel.selectedSession = viewModel.sessions.first { $0.sessionID == id }
                            }
                        }
                    )) { session in
                        SessionRowView(session: session)
                            .contextMenu {
                                Button("Delete", role: .destructive) {
                                    Task {
                                        await viewModel.deleteSession(session)
                                    }
                                }
                            }
                    }
                    .listStyle(.sidebar)
                }
            }
            .frame(width: 280)
            .background(Color("Surface"))

            Divider()

            // Session Detail
            if let session = viewModel.selectedSession {
                SessionDetailView(session: session)
            } else {
                EmptyStateView(
                    icon: "doc.text.magnifyingglass",
                    title: "Select a Session",
                    message: "Choose a session from the list to view details, export reports, or undo changes."
                )
            }
        }
        .task {
            await viewModel.loadSessions()
        }
    }
}

struct SessionRowView: View {
    let session: SessionState

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(FormatHelpers.formatDate(session.createdAt))
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Color("TextPrimary"))

                Spacer()

                SessionStatusBadge(status: session.status)
            }

            HStack(spacing: 12) {
                Label("\(session.stats.processed)", systemImage: "film")
                Label(FormatHelpers.formatBytesDecimal(session.stats.bytesSaved), systemImage: "arrow.down.circle")
                Label(FormatHelpers.formatDuration(session.stats.elapsedSeconds), systemImage: "clock")
            }
            .font(.system(size: 11))
            .foregroundStyle(Color("TextSecondary"))

            HStack(spacing: 12) {
                Text("Success: \(session.stats.succeeded)")
                    .foregroundStyle(Color("Success"))
                Text("Failed: \(session.stats.failed)")
                    .foregroundStyle(session.stats.failed > 0 ? Color("Danger") : Color("TextTertiary"))
                Text("Skipped: \(session.stats.skipped)")
                    .foregroundStyle(session.stats.skipped > 0 ? Color("Warning") : Color("TextTertiary"))
            }
            .font(.system(size: 10))
        }
        .padding(.vertical, 8)
    }
}

struct SessionStatusBadge: View {
    let status: SessionStatus

    var body: some View {
        Text(statusText)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(statusColor)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(statusColor.opacity(0.15))
            .clipShape(Capsule())
    }

    private var statusText: String {
        switch status {
        case .idle: return "Idle"
        case .scanning: return "Scanning"
        case .processing: return "Processing"
        case .paused: return "Paused"
        case .completed: return "Completed"
        case .failed: return "Failed"
        case .cancelled: return "Cancelled"
        }
    }

    private var statusColor: Color {
        switch status {
        case .idle: return Color("TextTertiary")
        case .scanning: return Color("Accent")
        case .processing: return Color("Accent")
        case .paused: return Color("Warning")
        case .completed: return Color("Success")
        case .failed: return Color("Danger")
        case .cancelled: return Color("Warning")
        }
    }
}

#Preview {
    HistoryView()
        .environmentObject(AppState())
}
