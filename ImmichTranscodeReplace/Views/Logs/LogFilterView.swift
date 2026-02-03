import SwiftUI

struct LogFilterView: View {
    @Binding var activeFilters: Set<LogLevel>
    @Binding var searchText: String
    let onExport: () -> Void
    let onClear: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            // Level Filters
            ForEach(LogLevel.allCases, id: \.self) { level in
                LogLevelFilterButton(
                    level: level,
                    isActive: activeFilters.contains(level),
                    action: {
                        if activeFilters.contains(level) {
                            activeFilters.remove(level)
                        } else {
                            activeFilters.insert(level)
                        }
                    }
                )
            }

            Divider()
                .frame(height: 20)

            // Search Field
            HStack {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12))
                    .foregroundStyle(Color("TextTertiary"))

                TextField("Search logs...", text: $searchText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))

                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(Color("TextTertiary"))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color("SurfaceElevated"))
            .cornerRadius(6)
            .frame(maxWidth: 250)

            Spacer()

            // Actions
            Button {
                onExport()
            } label: {
                Label("Export", systemImage: "square.and.arrow.up")
                    .font(.system(size: 12))
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color("TextSecondary"))

            Button {
                onClear()
            } label: {
                Label("Clear", systemImage: "trash")
                    .font(.system(size: 12))
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color("TextSecondary"))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Color("Surface"))
    }
}

struct LogLevelFilterButton: View {
    let level: LogLevel
    let isActive: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Circle()
                    .fill(Color(level.colorName))
                    .frame(width: 8, height: 8)

                Text(level.rawValue.capitalized)
                    .font(.system(size: 11, weight: .medium))
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(isActive ? Color(level.colorName).opacity(0.15) : Color.clear)
            .cornerRadius(4)
        }
        .buttonStyle(.plain)
        .foregroundStyle(isActive ? Color(level.colorName) : Color("TextTertiary"))
    }
}

#Preview {
    LogFilterView(
        activeFilters: .constant(Set(LogLevel.allCases)),
        searchText: .constant(""),
        onExport: {},
        onClear: {}
    )
}
