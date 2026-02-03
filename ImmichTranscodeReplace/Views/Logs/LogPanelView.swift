import SwiftUI

struct LogPanelView: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        VStack(spacing: 0) {
            // Filter Bar
            LogFilterView(
                activeFilters: $appState.logViewModel.activeFilters,
                searchText: $appState.logViewModel.searchText,
                onExport: { appState.logViewModel.saveLogsToFile() },
                onClear: { appState.logViewModel.clearLogs() }
            )

            Divider()

            // Log Content
            if appState.logViewModel.filteredEntries.isEmpty {
                EmptyStateView(
                    icon: "doc.text",
                    title: appState.logViewModel.entries.isEmpty ? "No Logs Yet" : "No Matching Logs",
                    message: appState.logViewModel.entries.isEmpty
                        ? "Log entries will appear here when processing starts."
                        : "Try adjusting your filters to see more entries."
                )
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            ForEach(appState.logViewModel.filteredEntries) { entry in
                                LogEntryView(entry: entry)
                                    .id(entry.id)
                            }
                        }
                        .padding(.vertical, 8)
                    }
                    .onChange(of: appState.logViewModel.filteredEntries.count) { _, _ in
                        if appState.logViewModel.autoScroll, let lastEntry = appState.logViewModel.filteredEntries.last {
                            withAnimation(.easeOut(duration: 0.2)) {
                                proxy.scrollTo(lastEntry.id, anchor: .bottom)
                            }
                        }
                    }
                }
            }

            // Status Bar
            HStack {
                Text("\(appState.logViewModel.filteredEntries.count) entries")
                    .font(.system(size: 11))
                    .foregroundStyle(Color("TextTertiary"))

                if appState.logViewModel.filteredEntries.count != appState.logViewModel.entries.count {
                    Text("(\(appState.logViewModel.entries.count) total)")
                        .font(.system(size: 11))
                        .foregroundStyle(Color("TextTertiary"))
                }

                Spacer()

                Toggle("Auto-scroll", isOn: $appState.logViewModel.autoScroll)
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .font(.system(size: 11))
                    .foregroundStyle(Color("TextTertiary"))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(Color("Surface"))
        }
        .background(Color("Background"))
    }
}

#Preview {
    LogPanelView()
        .environmentObject(AppState())
}
