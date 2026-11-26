import AppKit
import Observation
import SwiftUI

/// The menu-bar icon. Left click opens the popover. Right click shows a short menu.
@MainActor
final class StatusItemController: NSObject, NSPopoverDelegate {
    private let model: AppModel
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let popover = NSPopover()

    init(model: AppModel) {
        self.model = model
        super.init()
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self
        popover.contentViewController = NSHostingController(rootView: PopoverView(model: model))
        if let button = item.button {
            button.target = self
            button.action = #selector(clicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        updateIcon()
    }

    /// Follows the model with Observation and redraws the icon on each change.
    private func updateIcon() {
        withObservationTracking {
            let state: MenuBarIcon.State = switch model.audio.status {
            case .running: .on
            case .callBypass: .call
            default: .bypassed
            }
            item.button?.image = MenuBarIcon.image(state)
        } onChange: { [weak self] in
            Task { @MainActor in self?.updateIcon() }
        }
    }

    @objc private func clicked(_ sender: NSStatusBarButton) {
        if NSApp.currentEvent?.type == .rightMouseUp {
            showMenu()
        } else if NSApp.currentEvent?.modifierFlags.contains(.option) == true {
            // Option-click toggles bypass without opening the popover (design direction §Menu-bar icon).
            model.isEnabled.toggle()
        } else if popover.isShown {
            popover.performClose(nil)
        } else {
            popover.show(relativeTo: sender.bounds, of: sender, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }

    private func showMenu() {
        let menu = NSMenu()
        let toggle = NSMenuItem(title: model.isEnabled ? String(localized: "Turn Equalizer Off")
                                                       : String(localized: "Turn Equalizer On"),
                                action: #selector(toggleEnabled), keyEquivalent: "")
        toggle.target = self
        menu.addItem(toggle)
        menu.addItem(.separator())
        let settings = NSMenuItem(title: String(localized: "Settings…"), action: #selector(openSettings), keyEquivalent: ",")
        settings.target = self
        menu.addItem(settings)
        menu.addItem(NSMenuItem(title: String(localized: "Quit Calmix"), action: #selector(NSApplication.terminate(_:)),
                                keyEquivalent: "q"))
        item.menu = menu
        item.button?.performClick(nil)
        item.menu = nil
    }

    @objc private func toggleEnabled() { model.isEnabled.toggle() }

    @objc private func openSettings() {
        NSApp.activate()
        NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
    }

    func popoverWillShow(_ notification: Notification) { model.isPopoverOpen = true }
    func popoverDidClose(_ notification: Notification) { model.isPopoverOpen = false }
}
