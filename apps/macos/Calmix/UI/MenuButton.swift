import AppKit
import SwiftUI

/// One entry of a native pop-up menu.
enum MenuEntry {
    case header(String)
    case item(String, subtitle: String? = nil, checked: Bool = false, enabled: Bool = true, action: @MainActor () -> Void)
    case separator
}

/// A button with a custom SwiftUI label that opens a native `NSMenu` below itself.
/// SwiftUI `Menu` cannot take the mockup's popup look on macOS, so the label is ours and the menu stays native.
struct MenuButton<Label: View>: View {
    let entries: () -> [MenuEntry]
    @ViewBuilder let label: () -> Label
    @State private var anchor = MenuAnchor()

    var body: some View {
        Button {
            anchor.popUp(entries())
        } label: {
            label()
        }
        .buttonStyle(.plain)
        .background(MenuAnchorView(anchor: anchor))
    }
}

/// Holds the AppKit view that the menu opens from.
@MainActor
final class MenuAnchor {
    weak var view: NSView?

    func popUp(_ entries: [MenuEntry]) {
        guard let view else { return }
        let menu = NSMenu()
        menu.autoenablesItems = false
        for entry in entries {
            switch entry {
            case .header(let title):
                menu.addItem(.sectionHeader(title: title))
            case .separator:
                menu.addItem(.separator())
            case let .item(title, subtitle, checked, enabled, action):
                let item = ActionMenuItem(title: title, action: action)
                item.subtitle = subtitle
                item.state = checked ? .on : .off
                item.isEnabled = enabled
                menu.addItem(item)
            }
        }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: view.bounds.height + 4), in: view)
    }
}

/// An `NSMenuItem` that runs a closure.
@MainActor
final class ActionMenuItem: NSMenuItem {
    private let handler: @MainActor () -> Void

    init(title: String, action: @escaping @MainActor () -> Void) {
        handler = action
        super.init(title: title, action: #selector(run), keyEquivalent: "")
        target = self
    }

    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    @objc private func run() { handler() }
}

private struct MenuAnchorView: NSViewRepresentable {
    let anchor: MenuAnchor

    func makeNSView(context: Context) -> NSView {
        let view = FlippedView()
        anchor.view = view
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) { anchor.view = nsView }
}

private final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}
