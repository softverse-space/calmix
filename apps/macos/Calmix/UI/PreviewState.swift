import CalmixCore
import Foundation

/// Sample state for the debug snapshot renderer. The live app never sets it.
/// It replaces the values that come from Core Audio, so the popover can render without a tap.
struct PreviewState {
    var deviceName: String
    var deviceSymbol: String
    var status: AudioController.Status
    var mode: EQMode
    var simpleGains: [Double]
    var mixerApps: [MixerApp]
    var isLinked: Bool
    var sampleRate: Double
    var cpuPercent: Double
}
