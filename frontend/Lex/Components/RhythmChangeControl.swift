import SwiftUI

struct RhythmChangeControl: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Binding var frequency: ReminderFrequency
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(frequency.subtitle)
                    .lexFont(LexTypography.body(16))
                    .foregroundStyle(LexColors.secondaryText(for: colorScheme, contrast: contrast))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Button(expanded ? "Done" : "Change") {
                    LexHaptics.tap()
                    withAnimation(LexTheme.springAnimation) { expanded.toggle() }
                }
                .lexFont(LexTypography.body(16))
                .foregroundStyle(LexColors.primaryText(for: colorScheme, contrast: contrast))
                .frame(minHeight: 44)
                .buttonStyle(.plain)
            }
            .accessibilityElement(children: .combine)

            if expanded {
                VStack(spacing: 8) {
                    ForEach(ReminderFrequency.allCases) { item in
                        row(item)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func row(_ item: ReminderFrequency) -> some View {
        let isSelected = frequency == item
        return Button {
            LexHaptics.tap()
            withAnimation(LexTheme.springAnimation) {
                frequency = item
                OnboardingPreferences.rhythm = item
            }
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.title)
                        .lexFont(LexTypography.body(17))
                    Text(item.subtitle)
                        .lexFont(LexTypography.caption(13))
                        .foregroundStyle(LexColors.secondaryText(for: colorScheme, contrast: contrast))
                }
                Spacer()
                Image(systemName: isSelected ? "checkmark" : "circle")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(isSelected ? LexColors.action(for: colorScheme, contrast: contrast) : LexColors.secondaryText(for: colorScheme, contrast: contrast))
            }
            .foregroundStyle(LexColors.primaryText(for: colorScheme, contrast: contrast))
            .padding(.vertical, 14)
            .padding(.horizontal, 16)
            .frame(minHeight: 44)
            .background {
                RoundedRectangle(cornerRadius: LexTheme.blockCornerRadius, style: .continuous)
                    .fill(
                        isSelected
                            ? LexColors.actionSurface(for: colorScheme, contrast: contrast)
                            : LexColors.quietFill(for: colorScheme, contrast: contrast)
                    )
            }
        }
        .buttonStyle(LexPressStyle())
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
