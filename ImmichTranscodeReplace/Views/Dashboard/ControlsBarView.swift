import SwiftUI

struct ControlsBarView: View {
    let isProcessing: Bool
    let isPaused: Bool
    let canStart: Bool
    let isScanning: Bool

    @Binding var backupEnabled: Bool
    @Binding var workerCount: Int

    let onScan: () -> Void
    let onStart: () -> Void
    let onDryRun: () -> Void
    let onPause: () -> Void
    let onResume: () -> Void
    let onStop: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SectionHeader(title: "CONTROLS")

            HStack(spacing: 16) {
                // Scan Button - always available when not processing
                if !isProcessing && !isPaused {
                    ControlButton(
                        title: isScanning ? "Scanning..." : (canStart ? "Re-scan" : "Scan"),
                        icon: "magnifyingglass",
                        style: canStart ? .outline : .primary,
                        isLoading: isScanning,
                        action: onScan
                    )
                    .disabled(isScanning)
                }

                // Start Button
                if canStart && !isProcessing && !isPaused && !isScanning {
                    ControlButton(
                        title: "Start",
                        icon: "play.fill",
                        style: .success,
                        action: onStart
                    )
                }

                // Resume Button
                if isPaused {
                    ControlButton(
                        title: "Resume",
                        icon: "forward.fill",
                        style: .primary,
                        action: onResume
                    )
                }

                // Pause Button
                if isProcessing {
                    ControlButton(
                        title: "Pause",
                        icon: "pause.fill",
                        style: .warning,
                        action: onPause
                    )
                }

                // Stop Button
                if isProcessing || isPaused {
                    ControlButton(
                        title: "Stop",
                        icon: "stop.fill",
                        style: .dangerOutline,
                        action: onStop
                    )
                }

                // Dry Run Button
                if canStart && !isProcessing && !isPaused && !isScanning {
                    ControlButton(
                        title: "Dry Run",
                        icon: "eye.fill",
                        style: .outline,
                        action: onDryRun
                    )
                }

                Spacer()

                // Options
                if !isProcessing && !isPaused {
                    HStack(spacing: 16) {
                        Toggle("Backup originals", isOn: $backupEnabled)
                            .font(.system(size: 13))
                            .foregroundStyle(Color("TextSecondary"))

                        HStack(spacing: 8) {
                            Text("Workers:")
                                .font(.system(size: 13))
                                .foregroundStyle(Color("TextSecondary"))

                            Picker("", selection: $workerCount) {
                                ForEach(1...4, id: \.self) { count in
                                    Text("\(count)").tag(count)
                                }
                            }
                            .pickerStyle(.segmented)
                            .frame(width: 120)
                        }
                    }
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
    }
}

struct ControlButton: View {
    let title: String
    let icon: String
    let style: ButtonStyleType
    var isLoading: Bool = false
    let action: () -> Void

    enum ButtonStyleType {
        case primary
        case success
        case warning
        case dangerOutline
        case outline
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if isLoading {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Image(systemName: icon)
                        .font(.system(size: 12, weight: .semibold))
                }

                Text(title)
                    .font(.system(size: 13, weight: .semibold))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(backgroundColor)
            .foregroundStyle(foregroundColor)
            .clipShape(Capsule())
            .overlay(
                Capsule()
                    .stroke(borderColor, lineWidth: style == .dangerOutline || style == .outline ? 1.5 : 0)
            )
        }
        .buttonStyle(.plain)
        .scaleEffect(1.0)
        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: isLoading)
    }

    private var backgroundColor: Color {
        switch style {
        case .primary: return Color("Accent")
        case .success: return Color("Success")
        case .warning: return Color("Warning")
        case .dangerOutline: return .clear
        case .outline: return .clear
        }
    }

    private var foregroundColor: Color {
        switch style {
        case .primary, .success, .warning: return .white
        case .dangerOutline: return Color("Danger")
        case .outline: return Color("TextPrimary")
        }
    }

    private var borderColor: Color {
        switch style {
        case .dangerOutline: return Color("Danger")
        case .outline: return Color("Border")
        default: return .clear
        }
    }
}

#Preview {
    VStack(spacing: 20) {
        ControlsBarView(
            isProcessing: false,
            isPaused: false,
            canStart: false,
            isScanning: false,
            backupEnabled: .constant(true),
            workerCount: .constant(1),
            onScan: {},
            onStart: {},
            onDryRun: {},
            onPause: {},
            onResume: {},
            onStop: {}
        )

        ControlsBarView(
            isProcessing: true,
            isPaused: false,
            canStart: false,
            isScanning: false,
            backupEnabled: .constant(true),
            workerCount: .constant(1),
            onScan: {},
            onStart: {},
            onDryRun: {},
            onPause: {},
            onResume: {},
            onStop: {}
        )
    }
    .padding()
    .background(Color("Background"))
}
