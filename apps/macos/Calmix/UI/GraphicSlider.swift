import CalmixCore
import SwiftUI

/// One vertical slider of the Simple EQ (mockup `.gcol`): value on top, track with a coloured fill from 0 dB,
/// frequency below. Drag or use the arrow keys. Double-click resets to 0 dB.
struct GraphicSlider: View {
    let frequency: Double
    let gain: Double
    let onChange: (Double) -> Void
    @Environment(\.colorScheme) private var colorScheme
    @FocusState private var isFocused: Bool

    private static let trackHeight: CGFloat = 96
    private var range: Double { GraphicEQ.gainRange.upperBound }

    var body: some View {
        VStack(spacing: 4) {
            Text(verbatim: Format.signed(gain, digits: gain.truncatingRemainder(dividingBy: 1) == 0 ? 0 : 1))
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(Theme.label2)
                .frame(height: 13)
            track
            Text(verbatim: Format.frequencyShort(frequency))
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(Theme.label3)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: Format.frequencyWithUnit(frequency)))
        .accessibilityValue(Text(verbatim: Format.gain(gain)))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: onChange(gain + 0.5)
            case .decrement: onChange(gain - 0.5)
            @unknown default: break
            }
        }
    }

    private var track: some View {
        let h = Self.trackHeight
        let knobY = h * (0.5 - gain / (2 * range))
        let color = Theme.color(forFrequency: frequency, dark: colorScheme == .dark)
        return ZStack(alignment: .top) {
            Capsule().fill(Theme.fill2).frame(width: 4, height: h)
            Rectangle().fill(Theme.label4).frame(height: 1).padding(.horizontal, 3).offset(y: h / 2 - 0.5)
            Capsule().fill(color.opacity(0.9))
                .frame(width: 4, height: abs(knobY - h / 2))
                .offset(y: min(knobY, h / 2))
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(.white)
                .frame(width: 18, height: 10)
                .shadow(color: .black.opacity(0.4), radius: 1.5, y: 1)
                .overlay { RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(.black.opacity(0.1), lineWidth: 0.5) }
                .offset(y: knobY - 5)
        }
        .frame(width: 22, height: h, alignment: .top)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0).onChanged { value in
            isFocused = true
            onChange((0.5 - Double(value.location.y / h)) * 2 * range)
        })
        .simultaneousGesture(TapGesture(count: 2).onEnded { onChange(0) })
        .focusable()
        .focusEffectDisabled()
        .focused($isFocused)
        .focusEffectDisabled()
        .onKeyPress(keys: [.upArrow, .downArrow, .rightArrow, .leftArrow, "0"]) { press in
            let step = press.modifiers.contains(.shift) ? 2.0 : 0.5
            switch press.key {
            case .upArrow, .rightArrow: onChange(gain + step)
            case .downArrow, .leftArrow: onChange(gain - step)
            default: onChange(0)
            }
            return .handled
        }
    }
}
