import SwiftUI

struct SignInView: View {
    @Environment(AppStore.self) private var store
    let onEmailSignedIn: (_ needsSetup: Bool) -> Void
    let onCreateAccount: () -> Void

    @State private var showEmailSheet = false

    var body: some View {
        ZStack {
            Color.appBackground.ignoresSafeArea()

            GeometryReader { proxy in
                ScrollView(.vertical, showsIndicators: false) {
                    VStack {
                        Spacer(minLength: 24)
                        centeredColumn
                            .frame(maxWidth: min(440, max(280, proxy.size.width - 48)))
                            .padding(.horizontal, 24)
                        Spacer(minLength: 24)
                    }
                    .frame(width: proxy.size.width)
                    .frame(minHeight: proxy.size.height)
                }
            }
        }
        .sheet(isPresented: $showEmailSheet) {
            EmailSignInSheet(
                onSuccess: { needsSetup in
                    showEmailSheet = false
                    onEmailSignedIn(needsSetup)
                },
                onSwitchToCreateAccount: {
                    showEmailSheet = false
                    onCreateAccount()
                }
            )
            .environment(store)
        }
    }

    private var centeredColumn: some View {
        VStack(spacing: 0) {
            // The same illustration is the app logo.
            ZStack {
                Circle()
                    .fill(Color.appSurface)
                    .frame(width: 250, height: 250)
                OnboardingIllustrationView()
            }
            .frame(width: 250, height: 260)

            Text("Welcome to Reviso")
                .font(.system(size: 32, weight: .bold))
                .foregroundStyle(Color.appHeading)
                .padding(.top, 28)

            Text("Your personal space to revise and practice, built only from the notes you import.")
                .font(.appBodyLarge(.regular))
                .foregroundStyle(Color.appBody)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: 380)
                .padding(.top, 10)

            VStack(spacing: 12) {
                Button {
                    showEmailSheet = true
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "envelope").font(.system(size: 16, weight: .medium))
                        Text("Sign in with email").font(.system(size: 17, weight: .semibold))
                    }
                }
                .buttonStyle(AiryPrimaryButtonStyle(height: 54))

                Button(action: onCreateAccount) {
                    HStack(spacing: 10) {
                        Image(systemName: "person.badge.plus").font(.system(size: 16, weight: .medium))
                        Text("Create account").font(.system(size: 17, weight: .semibold))
                    }
                }
                .buttonStyle(AirySecondaryButtonStyle(height: 54))
            }
            .padding(.top, 32)

            HStack(spacing: 6) {
                Image(systemName: "lock").font(.appCaption(.regular))
                Text("Your account and notes are saved on this iPad only.")
                    .font(.appLabel(.medium))
            }
            .foregroundStyle(Color.appBody)
            .multilineTextAlignment(.center)
            .padding(.top, 24)
        }
        // Figma places the block 24pt above true centre.
        .padding(.bottom, 60)
    }
}

private struct EmailSignInSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppStore.self) private var store

    let onSuccess: (_ needsSetup: Bool) -> Void
    let onSwitchToCreateAccount: () -> Void

    @State private var email = ""
    @State private var password = ""
    @State private var showPassword = false
    @State private var errorMessage: String?

    private var fieldShape: RoundedRectangle { RoundedRectangle(cornerRadius: 12, style: .continuous) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Sign in with email")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(Color.appHeading)
                    Text("Enter the email and password you registered with.")
                        .font(.system(size: 14))
                        .foregroundStyle(Color.appBody)
                }
                Spacer(minLength: 12)
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.appCaption(.semibold))
                        .foregroundStyle(Color.appHeading)
                        .frame(width: 32, height: 32)
                        .background(Circle().fill(Color.appSurface))
                        .overlay(Circle().stroke(Color.appBorder, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close")
            }

            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Email address")
                        .font(.appBody(.medium))
                        .foregroundStyle(Color.appBody)

                    TextField("", text: $email, prompt: Text("Enter your email address").foregroundStyle(Color.appSecondaryText))
                        .font(.system(size: 16))
                        .foregroundStyle(Color.appHeading)
                        .textContentType(.emailAddress)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(.leading, 16)
                        .padding(.trailing, 12)
                        .frame(height: 52)
                        .background(fieldShape.fill(Color.appSurface))
                        .overlay(fieldShape.stroke(Color.appBorder, lineWidth: 1))
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("Password")
                        .font(.appBody(.medium))
                        .foregroundStyle(Color.appBody)

                    HStack(spacing: 8) {
                        Group {
                            if showPassword {
                                TextField("", text: $password, prompt: Text("Enter your password").foregroundStyle(Color.appSecondaryText))
                            } else {
                                SecureField("", text: $password, prompt: Text("Enter your password").foregroundStyle(Color.appSecondaryText))
                            }
                        }
                        .font(.system(size: 16))
                        .foregroundStyle(Color.appHeading)
                        .textContentType(.password)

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
                    .padding(.leading, 16)
                    .padding(.trailing, 12)
                    .frame(height: 52)
                    .background(fieldShape.fill(Color.appSurface))
                    .overlay(fieldShape.stroke(Color.appBorder, lineWidth: 1))
                }

                if let errorMessage {
                    Text(errorMessage)
                        .font(.appLabel(.medium))
                        .foregroundStyle(Color.appDestructive)
                }
            }
            .padding(.top, 24)

            Button {
                attemptSignIn()
            } label: {
                Text("Sign in").font(.system(size: 17, weight: .semibold))
            }
            .buttonStyle(AiryPrimaryButtonStyle(height: 54))
            .padding(.top, 24)

            HStack(spacing: 4) {
                Text("New to Reviso?")
                    .font(.system(size: 14))
                    .foregroundStyle(Color.appBody)
                Button("Create account") {
                    onSwitchToCreateAccount()
                }
                .font(.appBody(.semibold))
                .foregroundStyle(Color(red: 0x54 / 255, green: 0x68 / 255, blue: 0xD4 / 255))
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 20)
        }
        // Bottom is 13pt: the fitted sheet adds ~19pt of its own, giving Figma's 32pt.
        .padding(EdgeInsets(top: 32, leading: 32, bottom: 13, trailing: 32))
        .frame(width: 520)
        .background(Color.appBackground)
        .ignoresSafeArea(.container, edges: .bottom)
        // Figma: a centred 520pt card rather than a bottom sheet.
        .presentationSizing(.fitted)
        .presentationBackground(Color.appBackground)
        .presentationCornerRadius(26)
    }

    private func attemptSignIn() {
        switch store.signInWithEmail(email: email, password: password) {
        case .success(let needsSetup):
            errorMessage = nil
            onSuccess(needsSetup)
        case .failure(let message):
            errorMessage = message
        }
    }
}
