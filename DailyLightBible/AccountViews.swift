import AuthenticationServices
import SwiftUI

/// Account + cloud sync UI, shared by onboarding and More.
/// Guest use stays fully available; signing in only turns on sync.
struct AccountSection: View {
    @EnvironmentObject var store: LightStore
    @State private var email = ""
    @State private var password = ""
    @State private var creatingAccount = false
    @State private var confirmDeleteAccount = false

    private var auth: AuthManager { store.auth }

    var body: some View {
        Group {
            if auth.isSignedIn, let user = auth.user {
                signedIn(user)
            } else {
                signedOut
            }
            if let message = auth.message {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
            }
        }
        .confirmationDialog("Delete your account?",
                            isPresented: $confirmDeleteAccount,
                            titleVisibility: .visible) {
            Button("Delete account and synced data", role: .destructive) {
                Task { _ = await auth.deleteAccount() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your account and the library synced to it will be removed from our server. Data on this device stays, and your subscription is managed by Apple and is not affected.")
        }
    }

    private func signedIn(_ user: AccountUser) -> some View {
        Group {
            LabeledContent("Signed in", value: user.label)
            LabeledContent("Cloud sync", value: syncLabel)
            Button("Sync now") {
                Task { await auth.reconcile() }
            }
            .disabled(auth.isSyncing)
            Button("Sign out") { auth.signOut() }
            Button("Delete account", role: .destructive) {
                confirmDeleteAccount = true
            }
        }
    }

    private var syncLabel: String {
        if auth.isSyncing { return "Syncing…" }
        if let last = auth.lastSyncedAt {
            let formatter = DateFormatter()
            formatter.timeStyle = .short
            formatter.dateStyle = .none
            return "On · \(formatter.string(from: last))"
        }
        return "On"
    }

    private var signedOut: some View {
        Group {
            Text("You are using Daily Light as a guest. Everything works, and your data stays on this device. Sign in to sync your bookmarks, notes, journal, and streak across devices.")
                .font(.footnote)
                .foregroundStyle(Theme.muted)
            SignInWithAppleButton(.signIn) { request in
                request.requestedScopes = [.fullName, .email]
            } onCompletion: { result in
                auth.handleApple(result)
            }
            .frame(height: 48)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            Button {
                auth.signInWithGoogle()
            } label: {
                HStack {
                    Image(systemName: "globe")
                    Text("Continue with Google")
                        .font(.headline)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 48)
            }
            .buttonStyle(.bordered)
            .disabled(auth.isWorking)
            emailForm
        }
    }

    private var emailForm: some View {
        Group {
            TextField("Email", text: $email)
                .textContentType(.emailAddress)
                .keyboardType(.emailAddress)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
            SecureField("Password (8+ characters)", text: $password)
                .textContentType(creatingAccount ? .newPassword : .password)
            Button(creatingAccount ? "Create account" : "Sign in with email") {
                Task {
                    if creatingAccount {
                        await auth.register(email: email, password: password)
                    } else {
                        await auth.login(email: email, password: password)
                    }
                    if auth.isSignedIn { password = "" }
                }
            }
            .disabled(auth.isWorking || email.isEmpty || password.count < 8)
            Button(creatingAccount
                   ? "Already have an account? Sign in"
                   : "New here? Create an account") {
                creatingAccount.toggle()
            }
            .font(.footnote)
            .foregroundStyle(Theme.gold)
        }
    }
}
