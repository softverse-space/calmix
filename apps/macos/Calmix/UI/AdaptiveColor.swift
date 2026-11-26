import SwiftUI

/// A colour with one value for the light and one for the dark appearance.
/// It resolves from the SwiftUI environment, so snapshots and previews get the correct value.
struct AdaptiveColor: ShapeStyle {
    let light: Color
    let dark: Color

    func resolve(in environment: EnvironmentValues) -> Color {
        environment.colorScheme == .dark ? dark : light
    }

    func color(_ dark: Bool) -> Color { dark ? self.dark : light }

    func opacity(_ value: Double) -> AdaptiveColor {
        AdaptiveColor(light: light.opacity(value), dark: dark.opacity(value))
    }
}
