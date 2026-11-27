import SwiftUI

/// Horizontal volume slider with the post-fader peak meter inside the track (mockup `.vol`).
/// The meter shows level × volume, so it can never pass the thumb. A peak tick holds for 0.9 s, then falls.
struct VolumeMeterSlider: View {
    let volume: Double
    /// Peak level 0…1 before the fader, or nil when there is no meter.
    let level: Float?
    var isMuted = false
    var isEnabled = true
    let onChange: (Double) -> Void

    @State private var peak: Double = 0
    @State private var peakTime = Date.distantPast
    @FocusState private var isFocused: Bool
    @Environment(\.colorScheme) private var colorScheme

    private var meter: Double {
        guard let level, !isMuted else { return 0 }
        return min(max(Double(level), 0), 1) * volume
    }

    var body: some View {
        let dark = colorScheme == .dark
        GeometryReader { geo in
            let w = geo.size.width
            ZStack(alignment: .leading) {
                ZStack(alignment: .leading) {
                    Rectangle().fill(Theme.fill2)
                    Rectangle().fill(Theme.fill3).frame(width: w * volume)
                    if meter > 0 {
                        LinearGradient(stops: [
                            .init(color: Theme.green.color(dark), location: 0),
                            .init(color: Theme.green.color(dark), location: 0.62),
                            .init(color: Theme.yellow.color(dark), location: 0.82),
                            .init(color: Theme.red.color(dark), location: 0.98),
                        ], startPoint: .leading, endPoint: .trailing)
                        .opacity(0.92)
                        .mask(alignment: .leading) { Rectangle().frame(width: w * meter) }
                    }
                    if level != nil, !isMuted, peak > 0.02 {
                        Rectangle().fill(Theme.label).opacity(0.55)
                            .frame(width: 2)
                            .offset(x: max(0, w * peak - 2))
                    }
                }
                .frame(height: 6)
                .clipShape(Capsule())

                Circle()
                    .fill(.white)
                    .frame(width: 16, height: 16)
                    .shadow(color: .black.opacity(0.4), radius: 1.5, y: 1)
                    .overlay { Circle().strokeBorder(.black.opacity(0.12), lineWidth: 0.5) }
                    .offset(x: w * volume - 8)
            }
            .frame(height: 16)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                guard isEnabled else { return }
                isFocused = true
                onChange(min(max(Double(value.location.x / w), 0), 1))
            })
        }
        .frame(height: 16)
        .opacity(isEnabled ? 1 : 0.5)
        .focusable(isEnabled)
        .focusEffectDisabled()
        .focused($isFocused)
        .onKeyPress(keys: [.upArrow, .downArrow, .leftArrow, .rightArrow]) { press in
            let step = press.modifiers.contains(.shift) ? 0.10 : 0.02
            let up = press.key == .upArrow || press.key == .rightArrow
            onChange(min(max(volume + (up ? step : -step), 0), 1))
            return .handled
        }
        .onChange(of: meter) { _, value in updatePeak(value) }
        .accessibilityElement(children: .ignore)
        .accessibilityValue(Text(isMuted ? "\(Int((volume * 100).rounded())) percent, muted" : "\(Int((volume * 100).rounded())) percent"))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: onChange(min(volume + 0.05, 1))
            case .decrement: onChange(max(volume - 0.05, 0))
            @unknown default: break
            }
        }
        .onAppear { peak = meter * 1.08 }
    }

    private func updatePeak(_ value: Double) {
        let now = Date()
        if value >= peak {
            peak = value
            peakTime = now
        } else if now.timeIntervalSince(peakTime) > 0.9 {
            // Falls half the track per second after the hold time.
            peak = max(value, peak - 0.5 * min(now.timeIntervalSince(peakTime) - 0.9, 0.25))
        }
    }
}
