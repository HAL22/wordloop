import SwiftUI

struct AccountMenu: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var showAccount = false

    var body: some View {
        Button {
            LexHaptics.tap()
            showAccount = true
        } label: {
            Image(systemName: "person")
                .font(.body.weight(.medium))
                .foregroundStyle(LexColors.primaryText(for: colorScheme, contrast: contrast))
                .frame(width: 42, height: 42)
                .background(LexColors.quietFill(for: colorScheme, contrast: contrast), in: Circle())
        }
        .accessibilityLabel("Account")
        .sheet(isPresented: $showAccount) {
            AccountSheet()
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .presentationCornerRadius(28)
        }
    }
}

private struct AccountSheet: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.dismiss) private var dismiss
    @Environment(AuthSession.self) private var auth
    @AppStorage(OnboardingPreferences.replayKey) private var replayOnLaunch = false
    @State private var confirmSignOut = false

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Account")
                        .lexFont(LexTypography.body(32))
                        .foregroundStyle(LexColors.primaryText(for: colorScheme, contrast: contrast))
                    Text(auth.email ?? "Signed in")
                        .lexFont(LexTypography.body(15))
                        .foregroundStyle(LexColors.secondaryText(for: colorScheme, contrast: contrast))
                }

                VStack(alignment: .leading, spacing: 8) {
                    Toggle(isOn: replayBinding) {
                        Text("Show onboarding every launch")
                            .lexFont(LexTypography.body(17))
                            .foregroundStyle(LexColors.primaryText(for: colorScheme, contrast: contrast))
                    }
                    .tint(LexColors.action(for: colorScheme, contrast: contrast))
                    .disabled(OnboardingPreferences.replayLockedByEnvironment || OnboardingPreferences.hasCompleted)
                    Text(replayCaption)
                        .lexFont(LexTypography.body(14))
                        .foregroundStyle(LexColors.secondaryText(for: colorScheme, contrast: contrast))
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer()

                Button("Sign Out", role: .destructive) {
                    confirmSignOut = true
                }
                .lexFont(LexTypography.body(16))
            }
            .padding(.horizontal, LexTheme.horizontalPadding)
            .padding(.top, 28)
            .padding(.bottom, 24)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(LexColors.background(for: colorScheme, contrast: contrast))
            .toolbar(.hidden, for: .navigationBar)
            .confirmationDialog("Sign out of Lex?", isPresented: $confirmSignOut, titleVisibility: .visible) {
                Button("Sign Out", role: .destructive) {
                    dismiss()
                    auth.signOut()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text(auth.email ?? "You’ll need to sign in again to see your words.")
            }
        }
    }

    private var replayBinding: Binding<Bool> {
        if OnboardingPreferences.replayLockedByEnvironment {
            return .constant(OnboardingPreferences.replayOnLaunch)
        }
        return $replayOnLaunch
    }

    private var replayCaption: String {
        if OnboardingPreferences.hasCompleted {
            return "You’ve finished the first run, so Lex won’t show it again."
        }
        if OnboardingPreferences.replayLockedByEnvironment {
            return "LEX_REPLAY_ONBOARDING is set for this run, so the switch waits until that variable is removed."
        }
        return "For testing, before the first run is finished. After that, Lex keeps it off."
    }
}
