//
//  AuthView.swift
//  KTPLIFE
//

import SwiftUI

struct AuthView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.pageTheme) private var pageTheme

    @Binding var email: String
    @Binding var password: String

    let signIn: () -> Void
    let showSignup: () -> Void
    let showResetPassword: () -> Void
    init(
        email: Binding<String>,
        password: Binding<String>,
        signIn: @escaping () -> Void,
        showSignup: @escaping () -> Void = {},
        showResetPassword: @escaping () -> Void = {}
    ) {
        self._email = email
        self._password = password
        self.signIn = signIn
        self.showSignup = showSignup
        self.showResetPassword = showResetPassword
    }

    private var canSignIn: Bool {
        !email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !password.isEmpty
    }

    var body: some View {
        VStack(alignment: .center, spacing: 28) {
            Spacer(minLength: 24)

            KTPLogoMark()
                .frame(maxWidth: .infinity, alignment: .center)

            VStack(alignment: .center, spacing: 14) {
                authField(
                    title: "Email",
                    prompt: "name@uga.edu",
                    text: $email
                )

                authSecureField(
                    title: "Password",
                    prompt: "Enter password",
                    text: $password
                )
            }

            Button(action: signIn) {
                Text("Sign In")
                    .font(AppFont.headline())
                    .appTextOnCard(opacity: canSignIn ? 1 : 0.5)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 18)
            }
            .buttonStyle(.plain)
            .background(canSignIn ? AppSurfaceColor.primaryControl : AppSurfaceColor.disabledControl, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(AppSurfaceColor.cardBorder, lineWidth: 1)
            }
            .disabled(!canSignIn)

            Button(action: showSignup) {
                Text("Back to Sign Up")
                    .font(AppFont.footnote(weight: .bold))
                    .appTextOnCardSecondary()
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
            }
            .buttonStyle(.plain)
            .loginCard(radius: 24)

           Button(action: showResetPassword) {
                Text("Reset Password")
                    .font(AppFont.footnote(weight: .bold))
                    .appTextOnCardSecondary()
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
            }
            .buttonStyle(.plain)
            .loginCard(radius: 24)

            Spacer()
        }
    }

    private func authField(title: String, prompt: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(AppFont.footnote(weight: .semibold))
                .appTextSecondary()

            HStack(spacing: 12) {
                TextField("", text: text, prompt: AppTextColor.prompt(
                    prompt,
                    role: .onCardPlaceholder,
                    theme: pageTheme,
                    colorScheme: colorScheme
                ))
                    .font(AppFont.subheadline())
                    .textInputAutocapitalization(.never)
                    .keyboardType(.emailAddress)
                    .autocorrectionDisabled()
                    .appTextOnCard()
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 18)
            .loginCard(radius: 24)
        }
    }

    private func authSecureField(title: String, prompt: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(AppFont.footnote(weight: .semibold))
                .appTextSecondary()

            HStack(spacing: 12) {
                SecureField("", text: text, prompt: AppTextColor.prompt(
                    prompt,
                    role: .onCardPlaceholder,
                    theme: pageTheme,
                    colorScheme: colorScheme
                ))
                    .font(AppFont.subheadline())
                    .textInputAutocapitalization(.never)
                    .appTextOnCard()
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 18)
            .loginCard(radius: 24)
        }
    }
}

#if DEBUG
#Preview("Auth") {
    AuthView(
        email: .constant(""),
        password: .constant(""),
        signIn: {},
        showSignup: {},
        showResetPassword: {}
    )
    .padding(20)
    .background(PageTheme.auth.previewBackground())
    .environment(\.pageTheme, PageTheme.auth)
}
#endif
