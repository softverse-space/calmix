import SwiftUI

/// Small rounded button (mockup `.btn`): neutral fill, or the accent colour when prominent.
struct QuietButtonStyle: ButtonStyle {
    var prominent = false
    var height: CGFloat = 22
    var fontSize: CGFloat = 12

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: fontSize, weight: .medium))
            .lineLimit(1)
            .padding(.horizontal, height < 20 ? 7 : 10)
            .frame(height: height)
            .foregroundStyle(prominent ? AnyShapeStyle(.white) : AnyShapeStyle(Theme.label))
            .background(prominent ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(configuration.isPressed ? Theme.fill3 : Theme.fill2),
                        in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .contentShape(Rectangle())
    }
}

/// Icon button (mockup `.icon-btn`): no fill until the pointer is over it.
struct IconButtonStyle: ButtonStyle {
    var size = CGSize(width: 24, height: 22)

    func makeBody(configuration: Configuration) -> some View {
        IconButtonBody(configuration: configuration, size: size)
    }
}

private struct IconButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let size: CGSize
    @State private var hover = false

    var body: some View {
        configuration.label
            .frame(width: size.width, height: size.height)
            .foregroundStyle(hover ? Theme.label : Theme.label2)
            .background(hover || configuration.isPressed ? AnyShapeStyle(Theme.fill2) : AnyShapeStyle(.clear),
                        in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .contentShape(Rectangle())
            .onHover { hover = $0 }
    }
}
