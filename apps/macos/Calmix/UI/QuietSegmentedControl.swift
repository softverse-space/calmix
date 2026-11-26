import SwiftUI

/// A quiet segmented control (mockup `.seg` and `.types`): the selected segment gets a raised neutral fill,
/// not the accent colour. Colour stays reserved for the audio.
struct QuietSegmentedControl<Value: Hashable, Content: View>: View {
    let values: [Value]
    @Binding var selection: Value
    var height: CGFloat = 26
    var segmentWidth: CGFloat?
    var horizontalPadding: CGFloat = 10
    var accessibilityLabel: Text
    @ViewBuilder let content: (Value) -> Content

    var body: some View {
        HStack(spacing: segmentWidth == nil ? 2 : 1) {
            ForEach(values, id: \.self) { value in
                let selected = value == selection
                Button {
                    selection = value
                } label: {
                    content(value)
                        .padding(.horizontal, segmentWidth == nil ? horizontalPadding : 0)
                        .frame(width: segmentWidth)
                        .frame(maxHeight: .infinity)
                        .foregroundStyle(selected ? Theme.label : (segmentWidth == nil ? Theme.label2 : Theme.label3))
                        .background {
                            if selected {
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .fill(Theme.fill3)
                                    .shadow(color: .black.opacity(0.18), radius: 1, y: 1)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? [.isSelected] : [])
            }
        }
        .padding(2)
        .frame(height: height)
        .background(Theme.fill1, in: RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous))
        .animation(.snappy(duration: 0.15), value: selection)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(accessibilityLabel)
    }
}
