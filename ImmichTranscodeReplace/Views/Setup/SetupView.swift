import SwiftUI

struct SetupView: View {
    @EnvironmentObject var appState: AppState
    @StateObject private var viewModel = SetupViewModel()

    var body: some View {
        ScrollView {
            VStack(spacing: 32) {
                // Header
                VStack(spacing: 12) {
                    Image(systemName: "arrow.triangle.2.circlepath.circle.fill")
                        .font(.system(size: 64))
                        .foregroundStyle(Color("Accent"))

                    Text("Immich Transcode Replace")
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundStyle(Color("TextPrimary"))

                    Text("Connect to your Immich server")
                        .font(.system(size: 15))
                        .foregroundStyle(Color("TextSecondary"))
                }
                .padding(.top, 20)

                // Connection Form
                VStack(spacing: 24) {
                    // Server URL
                    VStack(alignment: .leading, spacing: 8) {
                        Text("SERVER URL")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Color("TextSecondary"))
                            .tracking(0.5)

                        TextField("http://192.168.1.20:2283", text: $viewModel.serverURL)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 14, design: .monospaced))
                            .autocorrectionDisabled()
                    }

                    // API Key
                    VStack(alignment: .leading, spacing: 8) {
                        Text("API KEY")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Color("TextSecondary"))
                            .tracking(0.5)

                        HStack {
                            if viewModel.showAPIKey {
                                TextField("Enter API key", text: $viewModel.apiKey)
                                    .textFieldStyle(.roundedBorder)
                                    .font(.system(size: 14, design: .monospaced))
                            } else {
                                SecureField("Enter API key", text: $viewModel.apiKey)
                                    .textFieldStyle(.roundedBorder)
                                    .font(.system(size: 14, design: .monospaced))
                            }

                            Button {
                                viewModel.showAPIKey.toggle()
                            } label: {
                                Image(systemName: viewModel.showAPIKey ? "eye.slash.fill" : "eye.fill")
                                    .foregroundStyle(Color("TextSecondary"))
                            }
                            .buttonStyle(.plain)
                        }

                        Toggle("Store in macOS Keychain", isOn: $viewModel.storeInKeychain)
                            .font(.system(size: 13))
                            .foregroundStyle(Color("TextSecondary"))
                    }

                    // Test Connection Button
                    Button {
                        Task {
                            await viewModel.testConnection(using: appState.apiClient)
                        }
                    } label: {
                        HStack {
                            if viewModel.isTestingConnection {
                                ProgressView()
                                    .controlSize(.small)
                                    .padding(.trailing, 4)
                            }
                            Text("Test Connection")
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(viewModel.serverURL.isEmpty || viewModel.apiKey.isEmpty || viewModel.isTestingConnection)

                    // Connection Status
                    if !viewModel.connectionChecks.isEmpty {
                        ConnectionStatusView(checks: viewModel.connectionChecks)
                    }

                    // Error Message
                    if let error = viewModel.connectionError {
                        HStack {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(Color("Danger"))
                            Text(error)
                                .font(.system(size: 13))
                                .foregroundStyle(Color("Danger"))
                        }
                        .padding(12)
                        .background(Color("Danger").opacity(0.1))
                        .cornerRadius(8)
                    }

                    // Save & Continue Button
                    Button {
                        Task {
                            await viewModel.saveConnection(appState: appState)
                        }
                    } label: {
                        HStack {
                            Text("Save & Continue")
                            Image(systemName: "arrow.right")
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Color("Success"))
                    .disabled(!viewModel.isConnectionValid)
                }
                .padding(24)
                .background(Color("Surface"))
                .cornerRadius(12)
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color("Border"), lineWidth: 1)
                )
            }
            .padding(40)
            .frame(maxWidth: 500)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color("Background"))
    }
}

#Preview {
    SetupView()
        .environmentObject(AppState())
}
