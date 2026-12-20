import SwiftUI

struct FilterPillBar: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Binding var selection: WordFilter
    var counts: [WordFilter: Int] = [:]

    private var visibleFilters: [WordFilter] {
        WordFilter.allCases.filter { filter in
            guard filter != .all, let count = counts[filter] else { return true }
            return count > 0
        }
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(visibleFilters) { filter in
                    let isSelected = selection == filter
                    Button {
                        LexHaptics.tap()
                        withAnimation(LexTheme.springAnimation) {
                            selection = filter
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Text(filter.rawValue)
                            if let count = counts[filter] {
                                Text("\(count)")
                                    .monospacedDigit()
                            }
                        }
                        .lexFont(LexTypography.caption(14))
                        .foregroundStyle(
                            isSelected
                                ? LexColors.action(for: colorScheme, contrast: contrast)
                                : LexColors.secondaryText(for: colorScheme, contrast: contrast)
                        )
                        .padding(.horizontal, 12)
                        .frame(minHeight: 44)
                        .background {
                            Capsule()
                                .fill(isSelected ? LexColors.actionSurface(for: colorScheme, contrast: contrast) : Color.clear)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(accessibilityName(for: filter))
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            .padding(.horizontal, LexTheme.horizontalPadding)
        }
        .scrollClipDisabled()
    }

    private func accessibilityName(for filter: WordFilter) -> String {
        guard let count = counts[filter] else { return filter.rawValue }
        return count == 1 ? "\(filter.rawValue), 1 word" : "\(filter.rawValue), \(count) words"
    }
}

#Preview {
    struct PreviewWrapper: View {
        @State private var filter: WordFilter = .all
        var body: some View { FilterPillBar(selection: $filter) }
    }
    return PreviewWrapper()
}
