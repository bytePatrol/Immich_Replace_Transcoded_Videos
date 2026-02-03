import SwiftUI

struct LogEntryView: View {
    let entry: LogEntry

    @State private var isHovered: Bool = false

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            // Timestamp
            Text(FormatHelpers.formatTime(entry.timestamp))
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(Color("TextTertiary"))
                .frame(width: 70, alignment: .leading)

            // Level indicator
            Circle()
                .fill(Color(entry.level.colorName))
                .frame(width: 8, height: 8)
                .padding(.top, 4)

            // Message
            Text(entry.message)
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(Color("TextPrimary"))
                .textSelection(.enabled)

            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
        .background(isHovered ? Color("SurfaceElevated") : Color.clear)
        .onHover { hovering in
            isHovered = hovering
        }
        .contextMenu {
            Button("Copy Message") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(entry.message, forType: .string)
            }

            if let assetID = entry.assetID {
                Button("Copy Asset ID") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(assetID, forType: .string)
                }
            }

            Divider()

            Button("Copy Full Entry") {
                let fullEntry = "[\(FormatHelpers.formatTime(entry.timestamp))] [\(entry.level.rawValue.uppercased())] \(entry.message)"
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(fullEntry, forType: .string)
            }
        }
    }
}

#Preview {
    VStack(spacing: 0) {
        LogEntryView(entry: LogEntry(level: .success, message: "Replaced Beach_Trip.MOV (186.6 MB saved)"))
        LogEntryView(entry: LogEntry(level: .info, message: "Processing 9d1e... (next in queue)"))
        LogEntryView(entry: LogEntry(level: .warning, message: "Skipped b2c4... (savings 3 MB < 10 MB threshold)"))
        LogEntryView(entry: LogEntry(level: .error, message: "Failed a1b2... (HTTP 500, retry 1/3)"))
        LogEntryView(entry: LogEntry(level: .debug, message: "Fetching page 1 of 12..."))
    }
    .padding(.vertical)
    .background(Color("Background"))
}
