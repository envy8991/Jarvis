import SwiftUI

struct AudioWaveform: View {
    enum State {
        case idle
        case listening
        case speaking
    }

    var amplitude: CGFloat
    var state: State

    private let barCount = 24

    var body: some View {
        GeometryReader { proxy in
            let barWidth = max(proxy.size.width / CGFloat(barCount * 2), 4)
            HStack(alignment: .center, spacing: barWidth / 2) {
                ForEach(0..<barCount, id: \.self) { index in
                    Capsule(style: .continuous)
                        .fill(gradient(for: index))
                        .frame(width: barWidth, height: barHeight(for: index, in: proxy.size.height))
                        .animation(.easeInOut(duration: 0.08), value: amplitude)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        }
    }

    private func gradient(for index: Int) -> LinearGradient {
        switch state {
        case .idle:
            return LinearGradient(colors: [.cyan.opacity(0.25), .cyan.opacity(0.05)], startPoint: .bottom, endPoint: .top)
        case .listening:
            return LinearGradient(colors: [.green.opacity(0.8), .cyan.opacity(0.3)], startPoint: .bottom, endPoint: .top)
        case .speaking:
            return LinearGradient(colors: [.red.opacity(0.8), .orange.opacity(0.4)], startPoint: .bottom, endPoint: .top)
        }
    }

    private func barHeight(for index: Int, in availableHeight: CGFloat) -> CGFloat {
        let normalizedIndex = CGFloat(index) / CGFloat(max(barCount - 1, 1))
        let base = sin(normalizedIndex * .pi)
        let dynamic = (0.35 + 0.65 * amplitude)
        let stateBoost: CGFloat
        switch state {
        case .idle:
            stateBoost = 0.35
        case .listening:
            stateBoost = 0.75
        case .speaking:
            stateBoost = 1.0
        }
        return max(8, availableHeight * base * dynamic * stateBoost)
    }
}
