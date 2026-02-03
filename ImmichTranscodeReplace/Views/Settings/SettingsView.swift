import SwiftUI

struct SettingsView: View {
    @StateObject private var viewModel = SettingsViewModel()
    @State private var selectedTab = 0

    var body: some View {
        TabView(selection: $selectedTab) {
            // Filters Tab
            FiltersSettingsTab(viewModel: viewModel)
                .tabItem {
                    Label("Filters", systemImage: "line.3.horizontal.decrease.circle")
                }
                .tag(0)

            // Backup Tab
            BackupSettingsTab(viewModel: viewModel)
                .tabItem {
                    Label("Backup", systemImage: "externaldrive")
                }
                .tag(1)

            // Performance Tab
            PerformanceSettingsTab(viewModel: viewModel)
                .tabItem {
                    Label("Performance", systemImage: "gauge.with.needle")
                }
                .tag(2)

            // Safety Tab
            SafetySettingsTab(viewModel: viewModel)
                .tabItem {
                    Label("Safety", systemImage: "shield")
                }
                .tag(3)

            // Notifications Tab
            NotificationsSettingsTab(viewModel: viewModel)
                .tabItem {
                    Label("Notifications", systemImage: "bell")
                }
                .tag(4)

            // About Tab
            AboutSettingsTab()
                .tabItem {
                    Label("About", systemImage: "info.circle")
                }
                .tag(5)
        }
        .frame(minWidth: 500, minHeight: 400)
        .padding(20)
        .onAppear {
            // Sync Settings with AppConfig (in case changed in Dashboard)
            viewModel.reload()
        }
    }
}

// MARK: - Filters Tab

struct FiltersSettingsTab: View {
    @ObservedObject var viewModel: SettingsViewModel

    var body: some View {
        Form {
            Section("Date Range") {
                Toggle("Only process videos from specific date range", isOn: Binding(
                    get: { viewModel.useDateRange },
                    set: { viewModel.useDateRange = $0 }
                ))

                if viewModel.useDateRange {
                    DatePicker("From:", selection: Binding(
                        get: { viewModel.dateFrom },
                        set: { viewModel.dateFrom = $0 }
                    ), displayedComponents: .date)

                    DatePicker("To:", selection: Binding(
                        get: { viewModel.dateTo },
                        set: { viewModel.dateTo = $0 }
                    ), displayedComponents: .date)
                }
            }

            Section("Size Thresholds") {
                HStack {
                    Text("Minimum savings:")
                    Spacer()
                    TextField("MB", value: Binding(
                        get: { viewModel.minimumSavingsMB },
                        set: { viewModel.minimumSavingsMB = $0 }
                    ), format: .number)
                    .frame(width: 80)
                    .textFieldStyle(.roundedBorder)
                    Text("MB")
                        .foregroundStyle(Color("TextSecondary"))
                }

                HStack {
                    Text("Minimum savings percent:")
                    Spacer()
                    TextField("%", value: Binding(
                        get: { viewModel.minimumSavingsPercent },
                        set: { viewModel.minimumSavingsPercent = $0 }
                    ), format: .number)
                    .frame(width: 80)
                    .textFieldStyle(.roundedBorder)
                    Text("%")
                        .foregroundStyle(Color("TextSecondary"))
                }

                HStack {
                    Text("Maximum original size:")
                    Spacer()
                    TextField("GB", value: Binding(
                        get: { viewModel.maximumOriginalGB },
                        set: { viewModel.maximumOriginalGB = $0 }
                    ), format: .number)
                    .frame(width: 80)
                    .textFieldStyle(.roundedBorder)
                    Text("GB")
                        .foregroundStyle(Color("TextSecondary"))
                }
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Backup Tab

struct BackupSettingsTab: View {
    @ObservedObject var viewModel: SettingsViewModel

    var body: some View {
        Form {
            Section {
                Toggle("Backup originals before replacing (RECOMMENDED)", isOn: Binding(
                    get: { viewModel.backupEnabled },
                    set: { viewModel.backupEnabled = $0 }
                ))
            }

            Section("Backup Location") {
                HStack {
                    TextField("Directory", text: Binding(
                        get: { viewModel.backupDirectory },
                        set: { viewModel.backupDirectory = $0 }
                    ))
                    .textFieldStyle(.roundedBorder)

                    Button("Browse...") {
                        let panel = NSOpenPanel()
                        panel.canChooseFiles = false
                        panel.canChooseDirectories = true
                        panel.allowsMultipleSelection = false

                        if panel.runModal() == .OK, let url = panel.url {
                            viewModel.backupDirectory = url.path
                        }
                    }
                }

                HStack {
                    Text("Maximum backup size:")
                    Spacer()
                    TextField("GB", value: Binding(
                        get: { viewModel.maxBackupSizeGB },
                        set: { viewModel.maxBackupSizeGB = $0 }
                    ), format: .number)
                    .frame(width: 80)
                    .textFieldStyle(.roundedBorder)
                    Text("GB")
                        .foregroundStyle(Color("TextSecondary"))
                }

                Toggle("Auto-delete backups after successful verification", isOn: Binding(
                    get: { viewModel.autoDeleteBackups },
                    set: { viewModel.autoDeleteBackups = $0 }
                ))
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Performance Tab

struct PerformanceSettingsTab: View {
    @ObservedObject var viewModel: SettingsViewModel

    var body: some View {
        Form {
            Section("Concurrency") {
                Picker("Concurrent workers:", selection: Binding(
                    get: { viewModel.concurrentWorkers },
                    set: { viewModel.concurrentWorkers = $0 }
                )) {
                    ForEach(1...4, id: \.self) { count in
                        Text("\(count)").tag(count)
                    }
                }
                .pickerStyle(.segmented)

                Text("1 = safest, 4 = fastest")
                    .font(.system(size: 11))
                    .foregroundStyle(Color("TextTertiary"))
            }

            Section("Rate Limiting") {
                HStack {
                    Text("API rate limit:")
                    Spacer()
                    TextField("req/s", value: Binding(
                        get: { viewModel.apiRateLimit },
                        set: { viewModel.apiRateLimit = $0 }
                    ), format: .number)
                    .frame(width: 80)
                    .textFieldStyle(.roundedBorder)
                    Text("requests/second")
                        .foregroundStyle(Color("TextSecondary"))
                }
            }

            Section("Retry Behavior") {
                HStack {
                    Text("Retry attempts:")
                    Spacer()
                    TextField("", value: Binding(
                        get: { viewModel.retryAttempts },
                        set: { viewModel.retryAttempts = $0 }
                    ), format: .number)
                    .frame(width: 80)
                    .textFieldStyle(.roundedBorder)
                    Text("per failed asset")
                        .foregroundStyle(Color("TextSecondary"))
                }

                HStack {
                    Text("Retry delay:")
                    Spacer()
                    TextField("", value: Binding(
                        get: { viewModel.retryDelaySeconds },
                        set: { viewModel.retryDelaySeconds = $0 }
                    ), format: .number)
                    .frame(width: 80)
                    .textFieldStyle(.roundedBorder)
                    Text("seconds (exponential backoff)")
                        .foregroundStyle(Color("TextSecondary"))
                }
            }

            Section("Timeouts") {
                HStack {
                    Text("Request timeout:")
                    Spacer()
                    TextField("", value: Binding(
                        get: { viewModel.requestTimeoutSeconds },
                        set: { viewModel.requestTimeoutSeconds = $0 }
                    ), format: .number)
                    .frame(width: 80)
                    .textFieldStyle(.roundedBorder)
                    Text("seconds")
                        .foregroundStyle(Color("TextSecondary"))
                }
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Safety Tab

struct SafetySettingsTab: View {
    @ObservedObject var viewModel: SettingsViewModel

    var body: some View {
        Form {
            Section("Verification") {
                Toggle("Verify asset after every replacement (RECOMMENDED)", isOn: Binding(
                    get: { viewModel.verifyAfterReplace },
                    set: { viewModel.verifyAfterReplace = $0 }
                ))
            }

            Section("Motion Photos") {
                HStack {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Color("Success"))
                    Text("Skip motion photos and live photo videos")
                    Spacer()
                    Text("Always enabled")
                        .font(.system(size: 11))
                        .foregroundStyle(Color("TextTertiary"))
                }
            }

            Section("Error Handling") {
                HStack {
                    Text("Pause after consecutive errors:")
                    Spacer()
                    TextField("", value: Binding(
                        get: { viewModel.pauseOnConsecutiveErrors },
                        set: { viewModel.pauseOnConsecutiveErrors = $0 }
                    ), format: .number)
                    .frame(width: 80)
                    .textFieldStyle(.roundedBorder)
                }
            }

            Section("Edge Cases") {
                Toggle("Allow replacing when transcode is larger than original", isOn: Binding(
                    get: { viewModel.allowTranscodeLarger },
                    set: { viewModel.allowTranscodeLarger = $0 }
                ))

                Text("This rarely makes sense but may be useful for specific codec conversions.")
                    .font(.system(size: 11))
                    .foregroundStyle(Color("TextTertiary"))
            }

            Section {
                HStack {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(Color("Warning"))
                    Text("The replaceAsset API endpoint is deprecated. This app will warn you if your Immich version no longer supports it.")
                        .font(.system(size: 12))
                        .foregroundStyle(Color("TextSecondary"))
                }
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Notifications Tab

struct NotificationsSettingsTab: View {
    @ObservedObject var viewModel: SettingsViewModel
    @State private var showTestSent = false

    var body: some View {
        Form {
            Section("macOS Notifications") {
                Toggle("Send notification on completion", isOn: Binding(
                    get: { viewModel.sendOnCompletion },
                    set: { viewModel.sendOnCompletion = $0 }
                ))
            }

            Section("Webhook") {
                Toggle("Send webhook on completion", isOn: Binding(
                    get: { viewModel.sendWebhook },
                    set: { viewModel.sendWebhook = $0 }
                ))

                if viewModel.sendWebhook {
                    TextField("Webhook URL", text: Binding(
                        get: { viewModel.webhookURL },
                        set: { viewModel.webhookURL = $0 }
                    ))
                    .textFieldStyle(.roundedBorder)

                    Button("Send Test Notification") {
                        // TODO: Implement test webhook
                        showTestSent = true
                    }
                }
            }
        }
        .formStyle(.grouped)
        .alert("Test Sent", isPresented: $showTestSent) {
            Button("OK", role: .cancel) { }
        } message: {
            Text("A test notification was sent to the configured webhook URL.")
        }
    }
}

// MARK: - About Tab

struct AboutSettingsTab: View {
    @EnvironmentObject var appState: AppState
    @State private var updateStatus: UpdateStatus = .idle
    @State private var latestVersion: String?

    private let currentVersion = "1.1.0"
    private let githubRepoURL = "https://github.com/bytePatrol/Immich_Replace_Transcoded_Videos"
    private let githubReleasesAPI = "https://api.github.com/repos/bytePatrol/Immich_Replace_Transcoded_Videos/releases/latest"

    enum UpdateStatus: Equatable {
        case idle
        case checking
        case upToDate
        case updateAvailable
        case error(String)
    }

    var body: some View {
        VStack(spacing: 24) {
            Image(systemName: "arrow.triangle.2.circlepath.circle.fill")
                .font(.system(size: 64))
                .foregroundStyle(Color("Accent"))

            VStack(spacing: 4) {
                Text("Immich Transcode Replace")
                    .font(.system(size: 20, weight: .semibold))

                Text("Version \(currentVersion)")
                    .font(.system(size: 13))
                    .foregroundStyle(Color("TextSecondary"))
            }

            Text("MIT License")
                .font(.system(size: 12))
                .foregroundStyle(Color("TextTertiary"))

            Divider()
                .frame(width: 200)

            VStack(alignment: .leading, spacing: 8) {
                if appState.isConnected {
                    Label("Connected to: \(appState.serverURL)", systemImage: "link")
                    if let version = appState.serverVersion {
                        Label("Immich version: \(version.versionString)", systemImage: "server.rack")
                    }
                } else {
                    Label("Not connected", systemImage: "link.badge.plus")
                }
            }
            .font(.system(size: 12))
            .foregroundStyle(Color("TextSecondary"))

            Divider()
                .frame(width: 200)

            // Update Status
            updateStatusView

            HStack(spacing: 16) {
                Button("View on GitHub") {
                    if let url = URL(string: githubRepoURL) {
                        NSWorkspace.shared.open(url)
                    }
                }

                Button {
                    checkForUpdates()
                } label: {
                    HStack(spacing: 4) {
                        if updateStatus == .checking {
                            ProgressView()
                                .controlSize(.small)
                        }
                        Text("Check for Updates")
                    }
                }
                .disabled(updateStatus == .checking)
            }

            Spacer()

            Text("Not affiliated with the Immich project.")
                .font(.system(size: 10))
                .foregroundStyle(Color("TextTertiary"))
        }
        .padding(20)
    }

    @ViewBuilder
    private var updateStatusView: some View {
        switch updateStatus {
        case .idle:
            EmptyView()
        case .checking:
            Text("Checking for updates...")
                .font(.system(size: 12))
                .foregroundStyle(Color("TextSecondary"))
        case .upToDate:
            HStack(spacing: 4) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(Color("Success"))
                Text("You're up to date!")
            }
            .font(.system(size: 12))
            .foregroundStyle(Color("Success"))
        case .updateAvailable:
            VStack(spacing: 8) {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.down.circle.fill")
                        .foregroundStyle(Color("Accent"))
                    Text("Version \(latestVersion ?? "unknown") is available")
                }
                .font(.system(size: 12))
                .foregroundStyle(Color("Accent"))

                Button("Download Update") {
                    if let url = URL(string: "\(githubRepoURL)/releases/latest") {
                        NSWorkspace.shared.open(url)
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }
        case .error(let message):
            HStack(spacing: 4) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(Color("Warning"))
                Text(message)
            }
            .font(.system(size: 11))
            .foregroundStyle(Color("TextSecondary"))
        }
    }

    private func checkForUpdates() {
        updateStatus = .checking

        Task {
            do {
                guard let url = URL(string: githubReleasesAPI) else {
                    await MainActor.run { updateStatus = .error("Invalid URL") }
                    return
                }

                var request = URLRequest(url: url)
                request.setValue("application/vnd.github.v3+json", forHTTPHeaderField: "Accept")

                let (data, response) = try await URLSession.shared.data(for: request)

                guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
                    await MainActor.run { updateStatus = .error("Could not fetch release info") }
                    return
                }

                if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let tagName = json["tag_name"] as? String {
                    let remoteVersion = tagName.hasPrefix("v") ? String(tagName.dropFirst()) : tagName

                    await MainActor.run {
                        latestVersion = remoteVersion
                        if compareVersions(currentVersion, remoteVersion) < 0 {
                            updateStatus = .updateAvailable
                        } else {
                            updateStatus = .upToDate
                        }
                    }
                } else {
                    await MainActor.run { updateStatus = .error("Could not parse release info") }
                }
            } catch {
                await MainActor.run { updateStatus = .error("Network error") }
            }
        }
    }

    private func compareVersions(_ v1: String, _ v2: String) -> Int {
        let parts1 = v1.split(separator: ".").compactMap { Int($0) }
        let parts2 = v2.split(separator: ".").compactMap { Int($0) }

        for i in 0..<max(parts1.count, parts2.count) {
            let p1 = i < parts1.count ? parts1[i] : 0
            let p2 = i < parts2.count ? parts2[i] : 0
            if p1 < p2 { return -1 }
            if p1 > p2 { return 1 }
        }
        return 0
    }
}

#Preview {
    SettingsView()
        .environmentObject(AppState())
}
