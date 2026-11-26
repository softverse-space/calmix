import CalmixCore
import Foundation

/// Values the popover shows. Each one comes from the live model, or from `previewState` in snapshots.
extension AppModel {
    var displayDeviceName: String? { previewState?.deviceName ?? audio.device?.name }

    var displayDeviceSymbol: String { previewState?.deviceSymbol ?? audio.device?.systemImage ?? "speaker.wave.2" }

    var displayStatus: AudioController.Status { previewState?.status ?? audio.status }

    var displaySampleRate: Double? { previewState?.sampleRate ?? audio.device?.sampleRate }

    var displayIsLinked: Bool { previewState?.isLinked ?? isLinkedToDevice }

    var displayMixerApps: [MixerApp] { previewState?.mixerApps ?? mixerApps }

    var displayMode: EQMode {
        get { previewState?.mode ?? eqMode }
        set {
            if previewState != nil { previewState?.mode = newValue } else { eqMode = newValue }
        }
    }

    var displaySimpleGains: [Double] { previewState?.simpleGains ?? simpleGains }

    func setDisplaySimpleGain(_ index: Int, _ db: Double) {
        if previewState != nil {
            let g = min(max((db * 2).rounded() / 2, GraphicEQ.gainRange.lowerBound), GraphicEQ.gainRange.upperBound)
            previewState?.simpleGains[index] = g
        } else {
            setSimpleGain(index, db)
        }
    }

    func applyDisplayQuickPreset(_ gains: [Double]) {
        if previewState != nil { previewState?.simpleGains = gains } else { applyQuickPreset(gains) }
    }

    /// True when the EQ processes audio now: switched on and not paused for a call.
    var isEQActive: Bool {
        guard isEnabled else { return false }
        if case .callBypass = displayStatus { return false }
        return true
    }

    /// The bands the graph shows: the 10 Simple bands or the Advanced preset.
    var displayBands: [EQBand] {
        displayMode == .simple ? GraphicEQ.bands(gains: displaySimpleGains) : preset.bands
    }
}
