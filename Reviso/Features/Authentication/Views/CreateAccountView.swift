import SwiftUI

struct CreateAccountView: View {
    @Environment(AppStore.self) private var store
    let onBackToSignIn: () -> Void
    let onAccountCreated: () -> Void

    @State private var email = ""
    @State private var password = ""
    @State private var confirmPassword = ""
    @State private var showPassword = false
    @State private var showConfirmPassword = false
    @State private var validationMessage: String?

    var body: some View {
        ZStack {
            Color.appBackground.ignoresSafeArea()

            GeometryReader { proxy in
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 0) {
                        topBar
                            .padding(.horizontal, 40)
                            .padding(.top, 8)

                        formColumn
                            .frame(maxWidth: min(440, max(280, proxy.size.width - 48)), alignment: .leading)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 46)
                            .padding(.bottom, 36)
                    }
                    .frame(width: proxy.size.width)
                }
            }
        }
    }

    private var topBar: some View {
        HStack(alignment: .top) {
            RevisoBackButton(label: "Back to sign in", action: onBackToSignIn)

            Spacer()

            VStack(alignment: .leading, spacing: 8) {
                Text("Step 1 of 2")
                    .font(.appLabel(.semibold))
                    .foregroundStyle(Color.appSecondaryText)

                HStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color.appPrimary)
                        .frame(width: 76, height: 4)
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color.appBorder)
                        .frame(width: 76, height: 4)
                }
            }
            .padding(.top, 4)
        }
    }

    /// Shared look for the three input fields.
    private func fieldChrome<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .padding(.leading, 16)
            .padding(.trailing, 12)
            .frame(height: 52)
            .surfaceCard(12)
    }

    private var formColumn: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Create account")
                    .font(.system(size: 32, weight: .bold))
                    .foregroundStyle(Color.appHeading)
                Text("Enter an email and a password. Next you\u{2019}ll pick your class and subjects.")
                    .font(.system(size: 15))
                    .foregroundStyle(Color.appBody)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Email address")
                        .font(.appBody(.medium))
                        .foregroundStyle(Color.appBody)

                    fieldChrome {
                        TextField("", text: $email, prompt: Text("Enter your email address").foregroundStyle(Color.appSecondaryText))
                            .font(.system(size: 16))
                            .foregroundStyle(Color.appHeading)
                            .textContentType(.emailAddress)
                            .keyboardType(.emailAddress)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("Password")
                        .font(.appBody(.medium))
                        .foregroundStyle(Color.appBody)

                    fieldChrome {
                        HStack(spacing: 8) {
                            Group {
                                if showPassword {
                                    TextField("", text: $password, prompt: Text("Minimum 6 characters").foregroundStyle(Color.appSecondaryText))
                                } else {
                                    SecureField("", text: $password, prompt: Text("Minimum 6 characters").foregroundStyle(Color.appSecondaryText))
                                }
                            }
                            .font(.system(size: 16))
                            .foregroundStyle(Color.appHeading)
                            .textContentType(.newPassword)

                            Button {
                                showPassword.toggle()
                            } label: {
                                Image(systemName: showPassword ? "eye.slash" : "eye")
                                    .font(.system(size: 16))
                                    .foregroundStyle(Color.appHeading)
                                    .frame(width: 24, height: 24)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("Confirm password")
                        .font(.appBody(.medium))
                        .foregroundStyle(Color.appBody)

                    fieldChrome {
                        HStack(spacing: 8) {
                            Group {
                                if showConfirmPassword {
                                    TextField("", text: $confirmPassword, prompt: Text("Re-enter your password").foregroundStyle(Color.appSecondaryText))
                                } else {
                                    SecureField("", text: $confirmPassword, prompt: Text("Re-enter your password").foregroundStyle(Color.appSecondaryText))
                                }
                            }
                            .font(.system(size: 16))
                            .foregroundStyle(Color.appHeading)
                            .textContentType(.newPassword)

                            Button {
                                showConfirmPassword.toggle()
                            } label: {
                                Image(systemName: showConfirmPassword ? "eye.slash" : "eye")
                                    .font(.system(size: 16))
                                    .foregroundStyle(Color.appHeading)
                                    .frame(width: 24, height: 24)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(.top, 28)

            if let validationMessage {
                Text(validationMessage)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Color.appDestructive)
                    .padding(.top, 10)
            }

            Button {
                submitRegistration()
            } label: {
                Text("Create account").font(.system(size: 17, weight: .semibold))
            }
            .buttonStyle(AiryPrimaryButtonStyle(height: 54))
            .padding(.top, 24)

            HStack(spacing: 4) {
                Text("Already have an account?")
                    .font(.appBody(.regular))
                    .foregroundStyle(Color.appBody)

                Button(action: onBackToSignIn) {
                    Text("Sign in")
                        .font(.appBody(.semibold))
                        .foregroundStyle(Color(red: 0x54 / 255, green: 0x68 / 255, blue: 0xD4 / 255))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 4)
                }
                .buttonStyle(.plain)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 20)
        }
    }

    private func submitRegistration() {
        guard password == confirmPassword else {
            validationMessage = "Passwords do not match."
            return
        }
        switch store.registerAccount(email: email, password: password) {
        case .success:
            validationMessage = nil
            onAccountCreated()
        case .failure(let message):
            validationMessage = message
        }
    }
}
