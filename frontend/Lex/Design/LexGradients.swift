import SwiftUI

struct AtmosphericBackground: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        LexColors.background(for: colorScheme, contrast: contrast)
            .ignoresSafeArea()
    }
}
