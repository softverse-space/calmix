import SwiftUI

/// Short message at the bottom of the popover, for example after a device change (mockup `.toast`).
struct ToastView: View {
    let text: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "speaker.wave.2").font(.system(size: 12)).accessibilityHidden(true)
            Text(verbatim: text).fixedSize(horizontal: false, vertical: true)
        }
        .font(.system(size: 12))
        .foregroundStyle(Theme.label)
        .padding(.horizontal, 12).padding(.vertical, 7)
        .background(Theme.menuBackground, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.separator, lineWidth: 0.5) }
        .shadow(color: .black.opacity(0.3), radius: 12, y: 8)
        .padding(.horizontal, 12)
        .padding(.bottom, 14)
        .accessibilityAddTraits(.updatesFrequently)
    }
}
