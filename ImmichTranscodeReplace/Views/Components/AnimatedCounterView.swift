import SwiftUI

struct AnimatedCounterView: View {
    let value: Int
    var format: String = "%d"
    var font: Font = .system(size: 28, weight: .bold, design: .rounded)
    var color: Color = Color("TextPrimary")

    @State private var displayValue: Int = 0

    var body: some View {
        Text(String(format: format, displayValue))
            .font(font)
            .foregroundStyle(color)
            .contentTransition(.numericText())
            .onChange(of: value) { _, newValue in
                withAnimation(.spring(response: 0.6, dampingFraction: 0.8)) {
                    displayValue = newValue
                }
            }
            .onAppear {
                displayValue = value
            }
    }
}

struct AnimatedBytesCounterView: View {
    let bytes: Int64
    var font: Font = .system(size: 28, weight: .bold, design: .rounded)
    var color: Color = Color("TextPrimary")

    var body: some View {
        Text(FormatHelpers.formatBytesDecimal(bytes))
            .font(font)
            .foregroundStyle(color)
            .contentTransition(.numericText())
    }
}

#Preview {
    VStack(spacing: 20) {
        AnimatedCounterView(value: 512)
        AnimatedCounterView(value: 1234, format: "%,d")
        AnimatedBytesCounterView(bytes: 46_170_898_432, color: Color("Success"))
    }
    .padding()
    .background(Color("Background"))
}
