import SwiftUI

@main
struct RevisoApp: App {
    @State private var store = AppStore()
    @State private var voiceAssistant = VoiceAssistantManager()

    var body: some Scene {
        WindowGroup {
            RootCoordinatorView()
                .environment(store)
                .environment(voiceAssistant)
                .preferredColorScheme(store.isDarkMode ? .dark : .light)
        }
    }
}

struct RootCoordinatorView: View {
    @Environment(AppStore.self) private var store
    @Environment(VoiceAssistantManager.self) private var voiceAssistant

    var body: some View {
        Group {
            if store.isSignedIn && store.hasOnboarded {
                MainShellView()
            } else {
                OnboardingFlowView()
            }
        }
        .animation(.easeInOut(duration: 0.25), value: store.hasOnboarded)
        .animation(.easeInOut(duration: 0.25), value: store.isSignedIn)
        .onAppear {
            AppStore.activeInstance = store
            voiceAssistant.attach(store: store)
            store.consumePendingSiriActionIfNeeded()
        }
        .onReceive(NotificationCenter.default.publisher(for: .revisoSiriNavigation)) { note in
            if let raw = note.object as? String, let target = SiriNavigationTarget(rawValue: raw) {
                store.handleSiriNavigation(target)
            }
        }
    }
}

enum OnboardingRoute: Hashable {
    case createAccount
    case studentSetup
}

struct OnboardingFlowView: View {
    @Environment(AppStore.self) private var store
    @State private var path: [OnboardingRoute] = []

    var body: some View {
        NavigationStack(path: $path) {
            SignInView(
                onEmailSignedIn: { needsSetup in
                    if needsSetup {
                        path.append(.studentSetup)
                    }
                },
                onCreateAccount: {
                    path.append(.createAccount)
                }
            )
            .navigationBarHidden(true)
            .navigationDestination(for: OnboardingRoute.self) { route in
                switch route {
                case .createAccount:
                    CreateAccountView(
                        onBackToSignIn: {
                            path.removeAll()
                        },
                        onAccountCreated: {
                            path.append(.studentSetup)
                        }
                    )
                    .navigationBarHidden(true)
                case .studentSetup:
                    StudentSetupView(
                        onBack: {
                            store.signOut()
                            path.removeAll()
                        }
                    )
                    .navigationBarHidden(true)
                }
            }
        }
        .onChange(of: store.isSignedIn) { _, isSignedIn in
            if !isSignedIn {
                path.removeAll()
            }
        }
    }
}
