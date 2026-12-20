import SwiftUI

struct ReminderFrequencySheet: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.dismiss) private var dismiss
    @State private var selection: ReminderFrequency = .balanced

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            Capsule()
                .fill(LexColors.secondaryText(for: colorScheme, contrast: contrast).opacity(0.3))
                .frame(width: 36, height: 5)
                .frame(maxWidth: .infinity)

            Text("Reminder rhythm")
                .lexFont(LexTypography.body(24))
                .foregroundStyle(LexColors.primaryText(for: colorScheme, contrast: contrast))

            Text("Choose how often Lex gently surfaces this word.")
                .lexFont(LexTypography.body(16))
                .foregroundStyle(LexColors.secondaryText(for: colorScheme, contrast: contrast))

            VStack(spacing: 12) {
                ForEach(ReminderFrequency.allCases) { frequency in
                    frequencyRow(frequency)
                }
            }

            LexPrimaryButton(title: "Save Preference") {
                dismiss()
            }
            .padding(.top, 8)
        }
        .padding(LexTheme.horizontalPadding)
        .padding(.bottom, 24)
        .background(LexColors.background(for: colorScheme, contrast: contrast))
    }

    private func frequencyRow(_ frequency: ReminderFrequency) -> some View {
        Button {
            withAnimation(LexTheme.springAnimation) {
                selection = frequency
            }
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(frequency.title)
                            .lexFont(LexTypography.body(17))
                        if frequency == .balanced {
                            Text("Recommended")
                                .lexFont(LexTypography.caption(11))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Capsule().fill(LexColors.quietFill(for: colorScheme, contrast: contrast)))
                        }
                    }
                    Text(frequency.subtitle)
                        .lexFont(LexTypography.caption(14))
                        .foregroundStyle(LexColors.secondaryText(for: colorScheme, contrast: contrast))
                }
                Spacer()
                Image(systemName: selection == frequency ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(
                        selection == frequency
                            ? LexColors.primaryText(for: colorScheme, contrast: contrast)
                            : LexColors.secondaryText(for: colorScheme, contrast: contrast)
                    )
            }
            .foregroundStyle(LexColors.primaryText(for: colorScheme, contrast: contrast))
            .padding(18)
            .background {
                RoundedRectangle(cornerRadius: LexTheme.cornerRadius, style: .continuous)
                    .fill(selection == frequency ? LexColors.card(for: colorScheme, contrast: contrast) : Color.clear)
                .overlay {
                    RoundedRectangle(cornerRadius: LexTheme.cornerRadius, style: .continuous)
                        .strokeBorder(
                            selection == frequency
                                ? LexColors.primaryText(for: colorScheme, contrast: contrast).opacity(0.4)
                                : LexColors.secondaryText(for: colorScheme, contrast: contrast).opacity(0.2),
                            lineWidth: 1
                        )
                }
            }
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    ReminderFrequencySheet()
}
