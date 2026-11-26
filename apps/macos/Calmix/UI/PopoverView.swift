import CalmixCore
import SwiftUI

/// The menu-bar popover (docs/design/mockup.html). Header, preset bar, banners, graph, then the Advanced
/// band strip and inspector or the Simple sliders, then the app mixer and the footer.
struct PopoverView: View {
    @Bindable var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HeaderView(model: model)
            PresetBar(model: model).padding(.bottom, 6)
            StatusBanner(model: model)
            EQGraphView(model: model)
            if model.displayMode == .simple {
                SimpleEQView(model: model).padding(.top, 10)
            } else {
                BandStrip(model: model).padding(.top, 10).padding(.bottom, 8)
                if let band = model.selectedBand {
                    BandInspector(model: model, band: band)
                }
            }
            MixerView(model: model).padding(.top, 14)
            FooterView(model: model)
        }
        .padding(Theme.popoverPadding)
        .frame(width: Theme.popoverWidth)
        .overlay(alignment: .bottom) {
            if let toast = model.toast {
                ToastView(text: toast).transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .animation(reduceMotion ? .easeOut(duration: 0.15) : .snappy(duration: 0.22), value: model.displayMode)
        .animation(.easeOut(duration: 0.2), value: model.toast)
        .animation(.snappy(duration: 0.2), value: model.displayStatus)
    }
}
