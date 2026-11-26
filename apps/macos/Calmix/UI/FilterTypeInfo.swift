import CalmixCore
import Foundation

/// Plain-language names of the filter types. The same names appear in the inspector, the tooltips,
/// VoiceOver and the "?" help (design direction §Filter types explained).
struct FilterTypeInfo {
    let type: FilterType

    init(_ type: FilterType) { self.type = type }

    var name: LocalizedStringResource {
        switch type {
        case .lowCut: "Low cut"
        case .lowShelf: "Low shelf"
        case .bell: "Bell"
        case .highShelf: "High shelf"
        case .highCut: "High cut"
        }
    }

    var alias: LocalizedStringResource {
        switch type {
        case .lowCut: "high-pass"
        case .lowShelf: "Bass"
        case .bell: "Peak"
        case .highShelf: "Treble"
        case .highCut: "low-pass"
        }
    }

    /// One sentence for the help popover.
    var summary: LocalizedStringResource {
        switch type {
        case .lowCut: "Removes rumble below the frequency."
        case .lowShelf: "Raises or lowers everything below the frequency."
        case .bell: "Raises or lowers a range around the frequency."
        case .highShelf: "Raises or lowers everything above the frequency."
        case .highCut: "Removes hiss and harshness above the frequency."
        }
    }

    /// The text under the type row in the inspector.
    var description: LocalizedStringResource {
        switch type {
        case .lowCut: "Removes rumble below the frequency. Cut filters have no gain: they only remove."
        case .highCut: "Removes hiss and harshness above the frequency. Cut filters have no gain: they only remove."
        default: summary
        }
    }

    /// Name of the third value: what Q does for this type.
    var qTitle: LocalizedStringResource {
        switch type {
        case .bell: "Width (Q)"
        case .lowShelf, .highShelf: "Slope (Q)"
        case .lowCut, .highCut: "Resonance (Q)"
        }
    }

    /// A qualitative word for the Q value.
    func qHint(_ q: Double) -> LocalizedStringResource {
        switch type {
        case .bell: q < 0.7 ? "wide" : (q < 2 ? "medium" : "narrow")
        case .lowShelf, .highShelf: q < 0.6 ? "gentle" : (q < 1 ? "medium" : "steep")
        // One biquad stage: the slope is fixed. Q only shapes the knee.
        case .lowCut, .highCut: "12 dB/oct"
        }
    }
}
