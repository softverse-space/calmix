#if DEBUG
import AppKit
import CalmixCore
import SwiftUI

/// Debug only: `Calmix --render-snapshots <dir>` renders the popover with sample data to PNG files and quits.
/// It never starts audio: the sample model has no output device, so the controller never builds a tap.
@MainActor
enum SnapshotRenderer {
    static func directory(from arguments: [String]) -> URL? {
        guard let i = arguments.firstIndex(of: "--render-snapshots"), i + 1 < arguments.count else { return nil }
        return URL(fileURLWithPath: arguments[i + 1], isDirectory: true)
    }

    static func run(into directory: URL) {
        Task { @MainActor in
            try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let cases: [(String, NSAppearance.Name, ColorScheme, EQMode, AudioController.Status)] = [
                ("popover-light-advanced", .aqua, .light, .advanced, .running),
                ("popover-dark-advanced", .darkAqua, .dark, .advanced, .running),
                ("popover-light-simple", .aqua, .light, .simple, .running),
                ("popover-dark-simple", .darkAqua, .dark, .simple, .running),
                ("popover-light-call", .aqua, .light, .advanced, .callBypass(app: "Microsoft Teams")),
            ]
            for (name, appearance, scheme, mode, status) in cases {
                let model = makeModel(mode: mode, status: status)
                let view = PopoverView(model: model)
                    .background(Theme.popoverBackground, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .shadow(color: .black.opacity(0.28), radius: 20, y: 12)
                    .padding(24)
                    .background(desktop(scheme))
                    .environment(\.colorScheme, scheme)
                await render(view, appearance: appearance, to: directory.appending(path: "\(name).png"))
            }
            await render(menuBarIcons, appearance: .aqua, to: directory.appending(path: "menubar-icons.png"))
            writeAppIcons(to: directory.appending(path: "appicon", directoryHint: .isDirectory))
            exit(0)
        }
    }

    // MARK: Sample data

    private static func makeModel(mode: EQMode, status: AudioController.Status) -> AppModel {
        let url = FileManager.default.temporaryDirectory.appending(path: "calmix-snapshot-\(UUID().uuidString).json")
        let model = AppModel(libraryURL: url)
        model.select(presetID: EQPreset.flatID)
        for band in model.preset.bands { model.removeBand(id: band.id) }
        let sample: [(FilterType, Double, Double, Double)] = [
            (.lowShelf, 80, 2.5, 0.71), (.bell, 180, -2.5, 1.6), (.bell, 420, -1.5, 1.0),
            (.bell, 2_500, 1.5, 1), (.bell, 6_500, -2, 3), (.highShelf, 10_500, 2, 0.71),
        ]
        for (type, f, g, q) in sample {
            model.addBand(frequency: f, gain: g)
            if var band = model.preset.bands.first(where: { abs($0.frequency - f) < 0.5 }) {
                band.type = type
                band.q = q
                model.update(band)
            }
        }
        model.saveAsNew(name: "Edifier Room")
        if var third = model.preset.bands.first(where: { abs($0.frequency - 420) < 0.5 }) {
            third.q = 1.21
            model.update(third)
            model.selectedBandID = third.id
        }
        model.spectrum.loadSample()
        model.previewState = PreviewState(
            deviceName: "Edifier (Realtek USB2.0)", deviceSymbol: "hifispeaker", status: status, mode: mode,
            simpleGains: [2, 3, 1, -1.5, -1, 0, 1.5, 2.5, 2, 3],
            mixerApps: [
                app("com.spotify.client", "Spotify", volume: 0.78, level: 0.82),
                app("com.apple.Safari", "Safari", volume: 0.55, level: 0.5),
                app("com.apple.Music", "Music", volume: 0.64, muted: true, level: 0.6),
                app("com.microsoft.teams2", "Microsoft Teams", volume: 0.9, excluded: true, level: nil),
            ],
            isLinked: true, sampleRate: 48_000, cpuPercent: 1.1)
        return model
    }

    private static func app(_ id: String, _ name: String, volume: Double, muted: Bool = false, excluded: Bool = false,
                            level: Float?) -> MixerApp {
        let icon = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id).map { NSWorkspace.shared.icon(forFile: $0.path) }
            ?? NSWorkspace.shared.icon(for: .application)
        return MixerApp(id: id, name: name, icon: icon, processBundleIDs: [id], isExcluded: excluded,
                        volume: volume, isMuted: muted, level: level)
    }

    private static func desktop(_ scheme: ColorScheme) -> some View {
        let colors: [Color] = scheme == .dark
            ? [Color(red: 0.11, green: 0.07, blue: 0.25), Color(red: 0.23, green: 0.11, blue: 0.36), Color(red: 0.05, green: 0.29, blue: 0.48)]
            : [Color(red: 0.56, green: 0.71, blue: 1), Color(red: 0.95, green: 0.71, blue: 0.85), Color(red: 1, green: 0.84, blue: 0.6)]
        return LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    private static var menuBarIcons: some View {
        HStack(spacing: 24) {
            ForEach([NSAppearance.Name.aqua, .darkAqua], id: \.self) { name in
                HStack(spacing: 18) {
                    ForEach([MenuBarIcon.State.on, .bypassed, .call], id: \.self) { state in
                        Image(nsImage: MenuBarIcon.image(state))
                            .renderingMode(.template)
                            .resizable()
                            .frame(width: 66, height: 48)
                    }
                }
                .foregroundStyle(name == .aqua ? Color.black.opacity(0.85) : .white.opacity(0.92))
                .padding(16)
                .background(name == .aqua ? Color(white: 0.95) : Color(white: 0.13), in: RoundedRectangle(cornerRadius: 10))
            }
        }
        .padding(16)
        .background(.white)
    }

    // MARK: Output

    private static func render(_ view: some View, appearance: NSAppearance.Name, to url: URL) async {
        let host = NSHostingView(rootView: view)
        host.appearance = NSAppearance(named: appearance)
        let size = host.fittingSize
        host.frame = NSRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: NSRect(x: -10_000, y: -10_000, width: size.width, height: size.height),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = host.appearance
        window.contentView = host
        window.orderFrontRegardless()
        try? await Task.sleep(for: .milliseconds(400))
        host.layoutSubtreeIfNeeded()
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
        host.cacheDisplay(in: host.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
        window.orderOut(nil)
    }

    private static func writeAppIcons(to directory: URL) {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for pixels in [16, 32, 64, 128, 256, 512, 1_024] {
            guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
                                             samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                             bytesPerRow: 0, bitsPerPixel: 0) else { continue }
            rep.size = NSSize(width: pixels, height: pixels)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
            AppIconArt.image(pixels: pixels).draw(in: NSRect(x: 0, y: 0, width: pixels, height: pixels))
            NSGraphicsContext.restoreGraphicsState()
            try? rep.representation(using: .png, properties: [:])?.write(to: directory.appending(path: "icon-\(pixels).png"))
        }
    }
}
#endif
