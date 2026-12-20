import AuthenticationServices
import SwiftUI

struct LoginView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(AuthSession.self) private var auth
    var startsAtForm = false
    @State private var name = ""
    @State private var email = ""
    @State private var password = ""
    @State private var isCreating = false
    @State private var showPassword = false
    @State private var showSignIn = false
    @FocusState private var focusedField: Field?

    private enum Field {
        case name, email, password
    }

    private var canSubmit: Bool {
        email.contains("@") && password.count >= 6 && !auth.isBusy
    }

    var body: some View {
        ZStack {
            LexColors.background(for: colorScheme, contrast: contrast).ignoresSafeArea()
            if showSignIn {
                signIn
            } else {
                welcome
            }
        }
        .animation(LexTheme.springAnimation, value: showSignIn)
        .onAppear {
            if startsAtForm { showSignIn = true }
        }
    }

    private var welcome: some View {
        VStack(spacing: 0) {
            LexMark(size: 84)
                .padding(.top, 28)

            Spacer(minLength: 20)

            welcomeWord

            Spacer(minLength: 28)

            Text("Welcome\nto Lex")
                .lexFont(LexTypography.body(36))
                .foregroundStyle(LexColors.primaryText(for: colorScheme, contrast: contrast))
                .multilineTextAlignment(.center)
                .lineSpacing(2)

            Text("A quiet place for the words you meet while reading.")
                .lexFont(LexTypography.body(15))
                .foregroundStyle(LexColors.secondaryText(for: colorScheme, contrast: contrast))
                .multilineTextAlignment(.center)
                .padding(.top, 12)
                .padding(.horizontal, 36)

            LexPrimaryButton(title: "Get Started", compact: true) {
                LexHaptics.tap()
                showSignIn = true
            }
            .padding(.top, 26)

            Spacer(minLength: 36)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var signIn: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 22) {
                HStack {
                    if startsAtForm {
                        Color.clear.frame(width: 44, height: 44)
                    } else {
                        Button {
                            LexHaptics.tap()
                            focusedField = nil
                            showSignIn = false
                        } label: {
                            Image(systemName: "chevron.left")
                                .font(.body.weight(.semibold))
                                .foregroundStyle(LexColors.primaryText(for: colorScheme, contrast: contrast))
                                .frame(width: 44, height: 44)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Back")
                    }
                    Spacer()
                }

                LexMark(size: 28)

                Text(isCreating ? "Create your account" : "Sign in to Lex")
                    .lexFont(LexTypography.body(28))
                    .foregroundStyle(LexColors.primaryText(for: colorScheme, contrast: contrast))
                    .multilineTextAlignment(.center)

                appleButton
                googleButton

                Text("or")
                    .lexFont(LexTypography.body(15))
                    .foregroundStyle(LexColors.secondaryText(for: colorScheme, contrast: contrast))

                fields

                if let message = auth.errorMessage {
                    LexNotice(message: message) {
                        auth.errorMessage = nil
                    }
                }

                LexPrimaryButton(
                    title: isCreating ? "Create Account" : "Continue with Email",
                    isLoading: auth.isBusy,
                    isEnabled: canSubmit
                ) {
                    submitIfReady()
                }

                Button(isCreating ? "Already Have an Account? Sign In" : "New Here? Create an Account") {
                    LexHaptics.tap()
                    withAnimation(LexTheme.springAnimation) {
                        isCreating.toggle()
                        auth.errorMessage = nil
                    }
                }
                .lexFont(LexTypography.body(15))
                .foregroundStyle(LexColors.secondaryText(for: colorScheme, contrast: contrast))
                .buttonStyle(.plain)
            }
            .padding(.horizontal, LexTheme.horizontalPadding)
            .padding(.top, 8)
            .padding(.bottom, 32)
            .lexReadableColumn()
        }
        .scrollDismissesKeyboard(.interactively)
    }

    private var fields: some View {
        VStack(alignment: .leading, spacing: 12) {
            if isCreating {
                labeledField("Name") {
                    TextField("What should Lex call you?", text: $name)
                        .textContentType(.name)
                        .focused($focusedField, equals: .name)
                        .submitLabel(.next)
                        .onSubmit { focusedField = .email }
                }
            }
            labeledField("Email") {
                TextField("you@example.com", text: $email)
                    .textContentType(.username)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.emailAddress)
                    .autocorrectionDisabled()
                    .focused($focusedField, equals: .email)
                    .submitLabel(.next)
                    .onSubmit { focusedField = .password }
            }
            labeledField("Password") {
                HStack {
                    if showPassword {
                        TextField("At least 6 characters", text: $password)
                            .textContentType(isCreating ? .newPassword : .password)
                            .focused($focusedField, equals: .password)
                            .submitLabel(.go)
                            .onSubmit { submitIfReady() }
                    } else {
                        SecureField("At least 6 characters", text: $password)
                            .textContentType(isCreating ? .newPassword : .password)
                            .focused($focusedField, equals: .password)
                            .submitLabel(.go)
                            .onSubmit { submitIfReady() }
                    }
                    Button {
                        showPassword.toggle()
                    } label: {
                        Image(systemName: showPassword ? "eye.slash" : "eye")
                            .foregroundStyle(LexColors.secondaryText(for: colorScheme, contrast: contrast))
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(showPassword ? "Hide password" : "Show password")
                }
            }
        }
    }

    private func labeledField<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .lexFont(LexTypography.body(13))
                .foregroundStyle(LexColors.secondaryText(for: colorScheme, contrast: contrast))
            content()
                .lexFont(LexTypography.body(16))
                .foregroundStyle(.primary)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(LexColors.secondaryBackground(for: colorScheme, contrast: contrast))
                )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var appleButton: some View {
        SignInWithAppleButton(.continue) { request in
            auth.prepareAppleRequest(request)
        } onCompletion: { result in
            Task { await auth.completeApple(result) }
        }
        .signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
        .frame(height: 50)
        .clipShape(Capsule(style: .continuous))
        .disabled(auth.isBusy)
        .accessibilityLabel("Continue with Apple")
    }

    private var googleButton: some View {
        Button {
            focusedField = nil
            LexHaptics.tap()
            Task { await auth.signInWithGoogle() }
        } label: {
            Text("Continue with Google")
                .lexFont(LexTypography.body(17, weight: .semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .foregroundStyle(LexColors.primaryText(for: colorScheme, contrast: contrast))
                .background {
                    Capsule(style: .continuous)
                        .fill(LexColors.card(for: colorScheme, contrast: contrast))
                        .overlay {
                            Capsule(style: .continuous)
                                .strokeBorder(LexColors.hairline(for: colorScheme, contrast: contrast), lineWidth: 1)
                        }
                }
        }
        .buttonStyle(LexPressStyle())
        .disabled(auth.isBusy)
    }

    private func submitIfReady() {
        guard canSubmit else { return }
        focusedField = nil
        Task {
            await auth.signInWithEmail(
                email: email,
                password: password,
                creating: isCreating,
                name: name
            )
        }
    }

    private var welcomeWord: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Ephemeral")
                .lexFont(LexTypography.display(44))
                .foregroundStyle(LexColors.primaryText(for: colorScheme, contrast: contrast))
            MarkedSentence(
                sentence: "She enjoyed the ephemeral beauty of the moment.",
                word: "ephemeral",
                size: 20
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 28)
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    LoginView()
        .environment(AuthSession())
}
