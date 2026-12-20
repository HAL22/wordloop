import SwiftUI

struct MiniStatCard: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    let stat: MiniStat

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(stat.title)
                .lexFont(LexTypography.caption(13))
                .foregroundStyle(LexColors.secondaryText(for: colorScheme, contrast: contrast))
                .tracking(0.6)
                .lexLineLimit(2)
            Text(stat.value)
                .lexFont(LexTypography.body(24))
                .foregroundStyle(LexColors.primaryText(for: colorScheme, contrast: contrast))
                .contentTransition(.numericText())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .paperCard(padding: 16)
    }
}

#Preview {
    ScrollView(.horizontal) {
        HStack {
            ForEach(MockData.miniStats) { MiniStatCard(stat: $0) }
        }
        .padding()
    }
}
