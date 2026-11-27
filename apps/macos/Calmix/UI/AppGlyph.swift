import AppKit
import SwiftUI

/// The small app glyph in the popover header: the app icon, variant A "Curve & Node".
struct AppGlyph: View {
    /// The icon body is 824 of 1024 points. The image is larger, so the body fills `size`.
    private static let size: CGFloat = 30
    private static let image = AppIconArt.image(pixels: 128)

    var body: some View {
        let full = Self.size * 1024 / 824
        Image(nsImage: Self.image)
            .resizable()
            .interpolation(.high)
            .frame(width: full, height: full)
            .frame(width: Self.size, height: Self.size)
            .shadow(color: .black.opacity(0.25), radius: 1.5, y: 1)
            .accessibilityHidden(true)
    }
}
