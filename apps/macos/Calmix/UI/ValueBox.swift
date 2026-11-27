import AppKit
import SwiftUI

/// A value field of the inspector (mockup `.field`): drag to scrub, arrow keys to nudge,
/// double-click or Return to type a value. Shift makes the drag fine.
struct ValueBox: View {
    let title: LocalizedStringResource
    let value: String
    var hint: String?
    var isAvailable = true
    /// The text that the edit field starts with.
    var editText: String = ""
    /// Called with the drag distance in points since the last call (right and up are positive).
    var onScrub: (Double) -> Void = { _ in }
    /// Called with +1 or −1 for an arrow key, times 4 with Shift.
    var onStep: (Int) -> Void = { _ in }
    /// Called with the typed text.
    var onCommit: (String) -> Void = { _ in }

    @State private var isEditing = false
    @State private var text = ""
    @State private var lastTranslation: CGSize = .zero
    @FocusState private var isFocused: Bool
    @FocusState private var isFieldFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title)
                .font(.system(size: 10, weight: .semibold))
                .tracking(0.4)
                .textCase(.uppercase)
                .foregroundStyle(Theme.label3)
                .lineLimit(1)
            valueView
        }
        .padding(.horizontal, 8)
        .padding(.top, 4).padding(.bottom, 5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(isAvailable ? AnyShapeStyle(Theme.fill1) : AnyShapeStyle(.clear),
                    in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            if !isAvailable {
                RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.separator, lineWidth: 0.5)
            }
        }
        .contentShape(Rectangle())
        .focusable(isAvailable && !isEditing)
        .focusEffectDisabled()
        .focused($isFocused)
        .gesture(scrub, isEnabled: isAvailable && !isEditing)
        .simultaneousGesture(TapGesture(count: 2).onEnded { startEditing() }, isEnabled: isAvailable)
        .onKeyPress(keys: [.upArrow, .downArrow, .leftArrow, .rightArrow, .return]) { press in
            guard isAvailable, !isEditing else { return .ignored }
            let big = press.modifiers.contains(.shift) ? 4 : 1
            switch press.key {
            case .upArrow, .rightArrow: onStep(big)
            case .downArrow, .leftArrow: onStep(-big)
            default: startEditing()
            }
            return .handled
        }
        .pointerStyle(isAvailable ? .columnResize : nil)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(title))
        .accessibilityValue(Text(verbatim: [value, hint].compactMap { $0 }.joined(separator: ", ")))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: onStep(1)
            case .decrement: onStep(-1)
            @unknown default: break
            }
        }
    }

    @ViewBuilder
    private var valueView: some View {
        if isEditing {
            TextField(text: $text) { Text(title) }
                .textFieldStyle(.plain)
                .font(.system(size: 13, design: .monospaced))
                .focused($isFieldFocused)
                .onSubmit { finishEditing(commit: true) }
                .onExitCommand { finishEditing(commit: false) }
                .onChange(of: isFieldFocused) { _, focused in if !focused { finishEditing(commit: true) } }
        } else if isAvailable {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(verbatim: value).font(.system(size: 13, design: .monospaced)).foregroundStyle(Theme.label)
                if let hint {
                    Text(verbatim: hint).font(.system(size: 10)).foregroundStyle(Theme.label3)
                }
            }
            .lineLimit(1)
        } else {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(verbatim: value).font(.system(size: 11)).foregroundStyle(Theme.label3)
                if let hint { Text(verbatim: hint).font(.system(size: 10)).foregroundStyle(Theme.label3) }
            }
            .lineLimit(1)
            .frame(height: 17)
        }
    }

    private var scrub: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                if value.translation == .zero { isFocused = true; lastTranslation = .zero }
                let dx = value.translation.width - lastTranslation.width
                let dy = value.translation.height - lastTranslation.height
                lastTranslation = value.translation
                let fine = NSEvent.modifierFlags.contains(.shift) ? 0.2 : 1
                let delta = Double(dx - dy) * fine
                if delta != 0 { onScrub(delta) }
            }
            .onEnded { _ in lastTranslation = .zero }
    }

    private func startEditing() {
        guard isAvailable else { return }
        text = editText
        isEditing = true
        isFieldFocused = true
    }

    private func finishEditing(commit: Bool) {
        guard isEditing else { return }
        isEditing = false
        if commit { onCommit(text) }
        isFocused = true
    }
}
