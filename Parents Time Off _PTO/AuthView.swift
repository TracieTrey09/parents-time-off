import AuthenticationServices
import SwiftUI

/// The first screen for someone who isn't signed in: Log In or Sign Up, both with
/// Sign in with Apple. Apple's button has no separate account form, so the two
/// tabs differ in wording and in the button's label; signing in for the first time
/// simply creates the account.
struct AuthView: View {
    private enum Mode: String, CaseIterable, Identifiable {
        case signUp = "Sign Up"
        case logIn = "Log In"

        var id: String { rawValue }
    }

    // Sizes that grow with the text size.
    @ScaledMetric private var logoSize = 120.0

    @State private var mode: Mode = .signUp
    @State private var errorMessage: String?

    private let auth = AuthSession.shared
    private let demo = DemoSession.shared

    var body: some View {
        ZStack {
            Rectangle()
                .fill(.ember)
                .ignoresSafeArea()
                .accessibilityHidden(true)

            ScrollView {
                VStack(spacing: 20) {
                    Image("AppLogo")
                        .resizable()
                        .scaledToFit()
                        .frame(width: logoSize, height: logoSize)
                        .clipShape(.rect(cornerRadius: 28))
                        .shadow(color: .black.opacity(0.2), radius: 12, y: 6)
                        .accessibilityLabel("App logo")

                    Picker("Account", selection: $mode) {
                        ForEach(Mode.allCases) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .colorScheme(.dark)

                    Text(mode == .signUp ? "Create your account" : "Welcome back")
                        .font(.largeTitle.bold())
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .accessibilityAddTraits(.isHeader)

                    Text(mode == .signUp
                         ? "Sign up with your Apple ID to share time off with the people you trust. There's no password to remember."
                         : "Log in with your Apple ID to pick up where you left off.")
                        .font(.title3)
                        .foregroundStyle(.white.opacity(0.9))
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 24)
                .padding(.top, 40)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            .safeAreaInset(edge: .bottom, spacing: 0) { controls }
        }
        .alert(
            "Couldn't Sign In",
            isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )
        ) {
            Button("OK") { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private var controls: some View {
        VStack(spacing: 16) {
            SignInWithAppleButton(mode == .signUp ? .signUp : .signIn) { request in
                request.requestedScopes = [.fullName, .email]
            } onCompletion: { result in
                errorMessage = auth.complete(result)
            }
            .signInWithAppleButtonStyle(.white)
            .frame(height: 52)
            // Apple's button doesn't refresh its label on its own, so rebuild it
            // when the tab changes.
            .id(mode)

            // Lets someone look around without an account.
            Button(action: demo.start) {
                Text("Try a Demo")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .tint(.white)
            .accessibilityHint("Explore the app with sample data. Nothing is saved.")

            Text("Apple lets you keep your email private. Your sign-in stays on this device.")
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.8))
                .multilineTextAlignment(.center)
        }
        .padding(24)
    }
}

#Preview {
    AuthView()
}
