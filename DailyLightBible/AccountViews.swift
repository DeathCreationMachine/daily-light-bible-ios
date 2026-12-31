import AuthenticationServices
import SwiftUI

/// Account + cloud sync UI, shared by onboarding and More.
/// Guest use stays fully available; signing in only turns on sync.
struct AccountSection: View {
    @Environment(\.l10n) private var L
    @EnvironmentObject var store: LightStore
    @State private var email = ""
    @State private var password = ""
    @State private var creatingAccount = false
    @State private var resettingPassword = false
    @State private var resetCode = ""
    @State private var newPassword = ""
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
        .confirmationDialog(L.t("Delete your account?"),
                            isPresented: $confirmDeleteAccount,
                            titleVisibility: .visible) {
            Button(L.t("Delete account and synced data"), role: .destructive) {
                Task { _ = await auth.deleteAccount() }
            }
            Button(L.t("Cancel"), role: .cancel) {}
        } message: {
            Text(L.t("Your account and the library synced to it will be removed from our server. Data on this device stays, and your subscription is managed by Apple and is not affected."))
        }
    }

    private func signedIn(_ user: AccountUser) -> some View {
        Group {
            LabeledContent(L.t("Signed in"), value: user.label)
            LabeledContent(L.t("Cloud sync"), value: syncLabel)
            Button(L.t("Sync now")) {
                Task { await auth.reconcile() }
            }
            .disabled(auth.isSyncing)
            Button(L.t("Sign out")) { auth.signOut() }
            Button(L.t("Delete account"), role: .destructive) {
                confirmDeleteAccount = true
            }
        }
    }

    private var syncLabel: String {
        if auth.isSyncing { return L.t("Syncing…") }
        if let last = auth.lastSyncedAt {
            let formatter = DateFormatter()
            formatter.timeStyle = .short
            formatter.dateStyle = .none
            formatter.locale = L.lang.locale
            return L.f("On · %@", formatter.string(from: last))
        }
        return L.t("On")
    }

    private var signedOut: some View {
        Group {
            Text(L.t("You are using Daily Light as a guest. Everything works, and your data stays on this device. Sign in to sync your bookmarks, notes, journal, and streak across devices."))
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
                    Text(L.t("Continue with Google"))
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
            TextField(L.t("Email"), text: $email)
                .textContentType(.emailAddress)
                .keyboardType(.emailAddress)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
            SecureField(L.t("Password (8+ characters)"), text: $password)
                .textContentType(creatingAccount ? .newPassword : .password)
            Button(creatingAccount ? L.t("Create account") : L.t("Sign in with email")) {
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
                   ? L.t("Already have an account? Sign in")
                   : L.t("New here? Create an account")) {
                creatingAccount.toggle()
            }
            .font(.footnote)
            .foregroundStyle(Theme.gold)
            if !creatingAccount {
                Button(L.t("Forgot password?")) { resettingPassword.toggle() }
                    .font(.footnote)
                    .foregroundStyle(Theme.gold)
                    .disabled(email.isEmpty || auth.isWorking)
            }
            if resettingPassword {
                Button(L.t("Send reset code")) {
                    Task { _ = await auth.requestPasswordReset(email: email) }
                }
                .disabled(email.isEmpty || auth.isWorking)
                TextField(L.t("Reset code"), text: $resetCode)
                    .keyboardType(.numberPad)
                    .textContentType(.oneTimeCode)
                SecureField(L.t("New password (8+ characters)"), text: $newPassword)
                    .textContentType(.newPassword)
                Button(L.t("Reset password")) {
                    Task {
                        if await auth.resetPassword(email: email, code: resetCode,
                                                    newPassword: newPassword) {
                            resettingPassword = false
                            resetCode = ""; newPassword = ""; password = ""
                        }
                    }
                }
                .disabled(resetCode.count < 6 || newPassword.count < 8 || auth.isWorking)
            }
        }
    }
}
