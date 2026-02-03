import SwiftUI

struct ContentView: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        NavigationSplitView {
            SidebarView()
        } detail: {
            DetailView()
        }
        .navigationSplitViewStyle(.balanced)
        .background(Color("Background"))
    }
}

struct SidebarView: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        List(selection: $appState.selectedNavigation) {
            Section {
                NavigationLink(value: AppState.NavigationItem.setup) {
                    Label("Setup", systemImage: "link")
                }

                NavigationLink(value: AppState.NavigationItem.dashboard) {
                    Label("Dashboard", systemImage: "gauge.with.dots.needle.bottom.50percent")
                }
                .disabled(!appState.isConnected)

                NavigationLink(value: AppState.NavigationItem.logs) {
                    Label("Logs", systemImage: "doc.text")
                }
                .disabled(!appState.isConnected)

                NavigationLink(value: AppState.NavigationItem.history) {
                    Label("History", systemImage: "clock")
                }
                .disabled(!appState.isConnected)
            }

            Section {
                NavigationLink(value: AppState.NavigationItem.settings) {
                    Label("Settings", systemImage: "gear")
                }
            }

            Section {
                ConnectionStatusBadge()
            }
        }
        .listStyle(.sidebar)
        .navigationSplitViewColumnWidth(min: 180, ideal: 200, max: 250)
    }
}

struct ConnectionStatusBadge: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        HStack {
            Circle()
                .fill(appState.isConnected ? Color("Success") : Color("TextTertiary"))
                .frame(width: 8, height: 8)

            Text(appState.isConnected ? "Online" : "Offline")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Color("TextSecondary"))
        }
        .padding(.vertical, 4)
    }
}

struct DetailView: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        Group {
            switch appState.selectedNavigation {
            case .setup:
                SetupView()
            case .dashboard:
                DashboardView()
            case .logs:
                LogPanelView()
            case .history:
                HistoryView()
            case .settings:
                SettingsView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color("Background"))
    }
}

#Preview {
    ContentView()
        .environmentObject(AppState())
}
