import SwiftUI
import Charts

struct DashboardView: View {
    @EnvironmentObject var appState: AppState
    @StateObject private var viewModel = DashboardViewModel()
    @State private var showScanResults = false

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                // Scanning Progress Section (shown during scan)
                if appState.isScanning {
                    ScanProgressView(progress: appState.scanProgress)
                }

                // Overview Section
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        SectionHeader(title: "OVERVIEW")
                        Spacer()
                        if appState.discoveryResult != nil {
                            Button {
                                showScanResults = true
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "list.bullet.rectangle")
                                    Text("View Details")
                                }
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(Color("Accent"))
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    StatsCardsView(
                        stats: appState.sessionStats,
                        discoveryResult: appState.discoveryResult,
                        isProcessing: appState.isProcessing
                    )
                }

                // Progress & Savings Section
                HStack(alignment: .top, spacing: 20) {
                    // Progress Ring
                    VStack(alignment: .leading, spacing: 16) {
                        SectionHeader(title: "PROGRESS")

                        ProgressRingView(
                            progress: appState.sessionStats.progressPercent / 100,
                            isProcessing: appState.isProcessing
                        )

                        if appState.isProcessing {
                            VStack(spacing: 4) {
                                if let eta = FormatHelpers.formatETA(
                                    processed: appState.sessionStats.processed,
                                    total: appState.sessionStats.totalEligible,
                                    elapsedSeconds: appState.sessionStats.elapsedSeconds
                                ) {
                                    Text("ETA: \(eta)")
                                        .font(.system(size: 13))
                                        .foregroundStyle(Color("TextSecondary"))
                                }

                                Text("Elapsed: \(FormatHelpers.formatDuration(appState.sessionStats.elapsedSeconds))")
                                    .font(.system(size: 13))
                                    .foregroundStyle(Color("TextTertiary"))
                            }
                        }
                    }
                    .padding(20)
                    .background(Color("Surface"))
                    .cornerRadius(12)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(Color("Border"), lineWidth: 1)
                    )

                    // Savings Chart
                    VStack(alignment: .leading, spacing: 16) {
                        SectionHeader(title: "SAVINGS")

                        SavingsChartView(potentialSavings: appState.discoveryResult?.potentialSavings ?? 0)
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity)
                    .background(Color("Surface"))
                    .cornerRadius(12)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(Color("Border"), lineWidth: 1)
                    )
                }

                // Current Asset Section
                if let currentAsset = appState.currentAsset {
                    CurrentAssetView(asset: currentAsset)
                }

                // Controls Section
                ControlsBarView(
                    isProcessing: appState.isProcessing,
                    isPaused: appState.isPaused,
                    canStart: appState.discoveryResult != nil && !appState.isProcessing,
                    isScanning: appState.isScanning,
                    backupEnabled: $viewModel.backupEnabled,
                    workerCount: $viewModel.workerCount,
                    onScan: {
                        viewModel.scan(using: appState, filters: AppConfig.load().filters)
                    },
                    onStart: {
                        Task {
                            // Use fresh config that includes synced Dashboard settings
                            await viewModel.startProcessing(using: appState, config: AppConfig.load())
                        }
                    },
                    onDryRun: {
                        Task {
                            // Use fresh config that includes synced Dashboard settings
                            await viewModel.startProcessing(using: appState, config: AppConfig.load(), dryRun: true)
                        }
                    },
                    onPause: { viewModel.pause(appState: appState) },
                    onResume: { viewModel.resume(appState: appState) },
                    onStop: { viewModel.showStopConfirmation = true }
                )

                // Error Message
                if let error = appState.scanError {
                    ErrorBannerView(message: error) {
                        appState.scanError = nil
                    }
                }
                if let error = viewModel.errorMessage {
                    ErrorBannerView(message: error) {
                        viewModel.errorMessage = nil
                    }
                }
            }
            .padding(24)
        }
        .background(Color("Background"))
        .alert("Stop Processing?", isPresented: $viewModel.showStopConfirmation) {
            Button("Cancel", role: .cancel) { }
            Button("Stop", role: .destructive) {
                viewModel.stop(appState: appState)
            }
        } message: {
            Text("Processing will stop after the current asset completes. You can resume later.")
        }
        .sheet(isPresented: $showScanResults) {
            if let result = appState.discoveryResult {
                ScanResultsView(result: result, isPresented: $showScanResults)
            }
        }
        .onAppear {
            // Sync Dashboard settings with AppConfig (in case changed in Settings)
            viewModel.reloadConfig()
        }
    }
}

struct SectionHeader: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(Color("TextSecondary"))
            .tracking(0.5)
    }
}

struct ErrorBannerView: View {
    let message: String
    let onDismiss: () -> Void

    var body: some View {
        HStack {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(Color("Danger"))

            Text(message)
                .font(.system(size: 13))
                .foregroundStyle(Color("TextPrimary"))

            Spacer()

            Button {
                onDismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 12))
                    .foregroundStyle(Color("TextSecondary"))
            }
            .buttonStyle(.plain)
        }
        .padding(16)
        .background(Color("Danger").opacity(0.1))
        .cornerRadius(8)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color("Danger").opacity(0.3), lineWidth: 1)
        )
    }
}

#Preview {
    DashboardView()
        .environmentObject(AppState())
}
