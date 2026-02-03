import SwiftUI
import os

@MainActor
final class HistoryViewModel: ObservableObject {
    @Published var sessions: [SessionState] = []
    @Published var selectedSession: SessionState?
    @Published var isLoading: Bool = false

    private let stateManager: StateManager
    private let logger = Logger(subsystem: "com.immich-tools.transcode-replace", category: "HistoryVM")

    init(stateManager: StateManager) {
        self.stateManager = stateManager
    }

    func loadSessions() async {
        isLoading = true
        sessions = await stateManager.listSessions()
        isLoading = false
    }

    func deleteSession(_ session: SessionState) async {
        do {
            try await stateManager.deleteSession(sessionID: session.sessionID)
            sessions.removeAll { $0.sessionID == session.sessionID }
            if selectedSession?.sessionID == session.sessionID {
                selectedSession = nil
            }
        } catch {
            logger.error("Failed to delete session: \(error.localizedDescription)")
        }
    }

    func selectSession(_ session: SessionState) {
        selectedSession = session
    }
}
