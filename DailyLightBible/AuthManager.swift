import Foundation
import AuthenticationServices
import Security
#if canImport(GoogleSignIn)
import GoogleSignIn
#endif
#if canImport(UIKit)
import UIKit
#endif

/// Optional accounts + cloud sync. Guest use is the default and stays
/// fully available with data only on this device; signing in (Apple,
/// Google, or email) syncs bookmarks, highlights, notes, journal,
/// streak, and plan progress through the Daily Light backend
/// (Cloudflare Worker + D1, last-write-wins). No ads, no tracking.
enum AuthConfig {
    static let baseURL = "https://daily-light-api.abdulrahman-apps.workers.dev"
    static let googleIOSClientID =
        "397907719436-g592iamfameaku52ngd72roohsr240fk.apps.googleusercontent.com"
}

struct AccountUser: Codable, Equatable {
    let id: String
    let email: String?
    let displayName: String?
    let providers: [String]
    let createdAt: String

    var label: String {
        if let displayName, !displayName.isEmpty { return displayName }
        if let email, !email.isEmpty { return email }
        return L10n.current.t("Signed in")
    }
}

private struct AuthResponse: Decodable {
    let ok: Bool
    let token: String?
    let user: AccountUser?
}

private struct SyncResponse: Decodable {
    let ok: Bool
    let conflict: Bool?
    let data: PersistedState?
    let updatedAt: Double
}

private struct AuthErrorBody: Decodable {
    let error: String?
}

private struct ResetRequestResponse: Decodable {
    let ok: Bool
    let deliveryConfigured: Bool?
}

enum AuthError: LocalizedError {
    case server(String)
    case network

    var errorDescription: String? {
        switch self {
        case .server(let code):
            switch code {
            case "invalid_credentials":
                return L10n.current.t("Email or password is incorrect.")
            case "email_already_registered":
                return L10n.current.t("That email already has an account. Sign in instead.")
            case "invalid_email_or_password":
                return L10n.current.t("Enter a valid email and a password of at least 8 characters.")
            case "rate_limited":
                return L10n.current.t("Too many attempts. Wait a minute and try again.")
            case "invalid_reset_code":
                return L10n.current.t("That reset code is invalid or expired. Request a new one.")
            case "unauthorized":
                return L10n.current.t("Your session expired. Sign in again.")
            default:
                return L10n.current.t("Sign-in failed. Try again in a moment.")
            }
        case .network:
            return L10n.current.t("Could not reach the server. Check your connection.")
        }
    }
}

/// Session token storage in the Keychain.
enum KeychainStore {
    private static let service = "com.abdulrahman.dailylightbible.auth"
    private static let account = "session-token"

    static func save(_ token: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
        var add = query
        add[kSecValueData as String] = Data(token.utf8)
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(add as CFDictionary, nil)
    }

    static func load() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func clear() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
    }
}

@MainActor
final class AuthManager: ObservableObject {
    @Published private(set) var user: AccountUser?
    @Published private(set) var isWorking = false
    @Published private(set) var isSyncing = false
    @Published private(set) var lastSyncedAt: Date?
    @Published var message: String?

    private(set) var sessionToken: String?
    private let session: URLSession
    private weak var store: LightStore?
    private var pushTask: Task<Void, Never>?

    var isSignedIn: Bool { user != nil }

    /// Local library version (ms epoch) for last-write-wins sync.
    private var localUpdatedAt: Double {
        get { UserDefaults.standard.double(forKey: "dl.syncUpdatedAt") }
        set { UserDefaults.standard.set(newValue, forKey: "dl.syncUpdatedAt") }
    }

    init() {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 20
        session = URLSession(configuration: config)
        sessionToken = KeychainStore.load()
        if sessionToken != nil {
            Task { await refreshMe() }
        }
    }

    /// Wire cloud sync to the app store: local changes schedule a
    /// debounced push; sign-in / app-active reconcile both ways.
    func attach(store: LightStore) {
        self.store = store
        store.dataChanged = { [weak self] in
            guard let self else { return }
            self.localUpdatedAt = Date().timeIntervalSince1970 * 1000
            self.schedulePush()
        }
        if sessionToken != nil {
            Task { await reconcile() }
        }
    }

    // MARK: - Sign-in methods

    /// Called from the SignInWithAppleButton completion. The identity
    /// token is verified server-side; nothing is trusted from the client.
    func handleApple(_ result: Result<ASAuthorization, Error>) {
        switch result {
        case .failure(let error):
            if let authError = error as? ASAuthorizationError,
               authError.code == .canceled {
                return
            }
            message = L10n.current.t("Apple sign-in failed. Try again.")
        case .success(let authorization):
            guard let credential =
                    authorization.credential as? ASAuthorizationAppleIDCredential,
                  let tokenData = credential.identityToken,
                  let identityToken = String(data: tokenData, encoding: .utf8)
            else {
                message = L10n.current.t("Apple sign-in failed. Try again.")
                return
            }
            var body: [String: Any] = ["identityToken": identityToken]
            if let name = credential.fullName {
                let parts = [name.givenName, name.familyName]
                    .compactMap { $0 }.filter { !$0.isEmpty }
                if !parts.isEmpty { body["displayName"] = parts.joined(separator: " ") }
            }
            Task { await perform { try await self.post("/auth/apple", body: body) } }
        }
    }

    func signInWithGoogle() {
        #if canImport(GoogleSignIn) && canImport(UIKit)
        guard let root = Self.rootViewController() else {
            message = L10n.current.t("Google sign-in failed. Try again.")
            return
        }
        isWorking = true
        GIDSignIn.sharedInstance.configuration =
            GIDConfiguration(clientID: AuthConfig.googleIOSClientID)
        GIDSignIn.sharedInstance.signIn(withPresenting: root) { [weak self] result, error in
            Task { @MainActor in
                guard let self else { return }
                self.isWorking = false
                if let error {
                    let nsError = error as NSError
                    if nsError.code != GIDSignInError.canceled.rawValue {
                        self.message = L10n.current.t("Google sign-in failed. Try again.")
                    }
                    return
                }
                guard let idToken = result?.user.idToken?.tokenString else {
                    self.message = L10n.current.t("Google sign-in failed. Try again.")
                    return
                }
                var body: [String: Any] = ["idToken": idToken]
                if let name = result?.user.profile?.name {
                    body["displayName"] = name
                }
                await self.perform { try await self.post("/auth/google", body: body) }
            }
        }
        #else
        message = L10n.current.t("Google sign-in is not available in this build.")
        #endif
    }

    func register(email: String, password: String) async {
        await perform {
            try await post("/auth/email/register",
                           body: ["email": email, "password": password])
        }
    }

    func login(email: String, password: String) async {
        await perform {
            try await post("/auth/email/login",
                           body: ["email": email, "password": password])
        }
    }

    /// Honest reset: returns true only when the backend has an email
    /// provider configured and accepted the request. Until then the UI
    /// says reset is unavailable instead of pretending a code was sent.
    func requestPasswordReset(email: String) async -> Bool {
        isWorking = true
        defer { isWorking = false }
        do {
            let data = try await requestData("/auth/email/reset/request",
                                             method: "POST",
                                             body: ["email": email], token: nil)
            let response = try JSONDecoder().decode(ResetRequestResponse.self, from: data)
            if response.deliveryConfigured == true {
                message = L10n.current.t("If that email has an account, a reset code is on its way. It expires in 30 minutes.")
                return true
            }
            message = L10n.current.t("Password reset by email is not available yet. Sign in with Apple or Google, or contact support for help.")
            return false
        } catch let error as AuthError {
            message = error.errorDescription
            return false
        } catch {
            message = AuthError.network.errorDescription
            return false
        }
    }

    func resetPassword(email: String, code: String, newPassword: String) async -> Bool {
        isWorking = true
        defer { isWorking = false }
        do {
            _ = try await requestData("/auth/email/reset/confirm",
                                      method: "POST",
                                      body: ["email": email, "code": code,
                                             "password": newPassword], token: nil)
            message = L10n.current.t("Password reset. Sign in with your new password.")
            return true
        } catch let error as AuthError {
            message = error.errorDescription
            return false
        } catch {
            message = AuthError.network.errorDescription
            return false
        }
    }

    func signOut() {
        let token = sessionToken
        clearLocalSession()
        #if canImport(GoogleSignIn)
        GIDSignIn.sharedInstance.signOut()
        #endif
        if let token {
            Task {
                _ = try? await requestData("/auth/logout", method: "POST",
                                           body: [:], token: token)
            }
        }
    }

    /// Apple-required in-app account deletion (also removes synced data).
    func deleteAccount() async -> Bool {
        guard let token = sessionToken else { return false }
        isWorking = true
        defer { isWorking = false }
        do {
            _ = try await requestData("/auth/me", method: "DELETE",
                                      body: nil, token: token)
            clearLocalSession()
            #if canImport(GoogleSignIn)
            GIDSignIn.sharedInstance.signOut()
            #endif
            return true
        } catch let error as AuthError {
            message = error.errorDescription
            return false
        } catch {
            message = AuthError.network.errorDescription
            return false
        }
    }

    func refreshMe() async {
        guard let token = sessionToken else { return }
        do {
            let data = try await requestData("/auth/me", method: "GET",
                                             body: nil, token: token)
            user = try JSONDecoder().decode(AuthResponse.self, from: data).user
        } catch AuthError.server(let code) where code == "unauthorized" {
            clearLocalSession()
        } catch {
            // Offline: stay signed in locally; sync retries later.
        }
    }

    // MARK: - Cloud sync

    /// Pull the server copy; newer side wins. Called on sign-in and
    /// when the app becomes active.
    func reconcile() async {
        guard let token = sessionToken, let store else { return }
        isSyncing = true
        defer { isSyncing = false }
        do {
            let data = try await requestData("/sync", method: "GET",
                                             body: nil, token: token)
            let remote = try JSONDecoder().decode(SyncResponse.self, from: data)
            if let remoteData = remote.data, remote.updatedAt > localUpdatedAt {
                store.applySyncedState(remoteData)
                localUpdatedAt = remote.updatedAt
                lastSyncedAt = Date()
            } else if localUpdatedAt > remote.updatedAt {
                await pushNow()
            } else {
                lastSyncedAt = Date()
            }
        } catch AuthError.server(let code) where code == "unauthorized" {
            clearLocalSession()
        } catch {
            // Offline: local data is safe; next change/active retries.
        }
    }

    private func schedulePush() {
        guard sessionToken != nil else { return }
        pushTask?.cancel()
        pushTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            guard !Task.isCancelled else { return }
            await self?.pushNow()
        }
    }

    private func pushNow() async {
        guard let token = sessionToken, let store else { return }
        isSyncing = true
        defer { isSyncing = false }
        do {
            let state = store.syncSnapshot()
            let stateData = try JSONEncoder().encode(state)
            let stateObject = try JSONSerialization.jsonObject(with: stateData)
            let body: [String: Any] = [
                "data": stateObject,
                "updatedAt": localUpdatedAt,
            ]
            let data = try await requestData("/sync", method: "PUT",
                                             body: body, token: token)
            let response = try JSONDecoder().decode(SyncResponse.self, from: data)
            if response.conflict == true, let remoteData = response.data,
               response.updatedAt > localUpdatedAt {
                // Another device wrote something newer; adopt it.
                store.applySyncedState(remoteData)
                localUpdatedAt = response.updatedAt
            }
            lastSyncedAt = Date()
        } catch AuthError.server(let code) where code == "unauthorized" {
            clearLocalSession()
        } catch {
            // Offline: will retry on next change or app-active.
        }
    }

    // MARK: - Plumbing

    private func clearLocalSession() {
        sessionToken = nil
        user = nil
        lastSyncedAt = nil
        pushTask?.cancel()
        KeychainStore.clear()
    }

    private func perform(_ action: () async throws -> AuthResponse) async {
        isWorking = true
        defer { isWorking = false }
        do {
            let response = try await action()
            if let token = response.token {
                sessionToken = token
                KeychainStore.save(token)
            }
            user = response.user
            message = nil
            if let user, let store {
                store.suppressDataChanged = true
                store.provider = user.providers.first ?? "account"
                store.userEmail = user.email
                if let name = user.displayName, !name.isEmpty {
                    store.userName = name
                }
                store.suppressDataChanged = false
            }
            await reconcile()
        } catch let error as AuthError {
            message = error.errorDescription
        } catch {
            message = AuthError.network.errorDescription
        }
    }

    private func post(_ path: String, body: [String: Any]) async throws -> AuthResponse {
        let data = try await requestData(path, method: "POST", body: body, token: nil)
        return try JSONDecoder().decode(AuthResponse.self, from: data)
    }

    private func requestData(_ path: String, method: String,
                             body: [String: Any]?, token: String?) async throws -> Data {
        guard let url = URL(string: AuthConfig.baseURL + path) else {
            throw AuthError.network
        }
        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = method
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let token {
            urlRequest.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        if let body {
            urlRequest.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: urlRequest)
        } catch {
            throw AuthError.network
        }
        guard let http = response as? HTTPURLResponse else { throw AuthError.network }
        guard (200...299).contains(http.statusCode) else {
            let code = (try? JSONDecoder().decode(AuthErrorBody.self, from: data))?.error
            throw AuthError.server(code ?? "http_\(http.statusCode)")
        }
        return data
    }

    #if canImport(UIKit)
    private static func rootViewController() -> UIViewController? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first { $0.isKeyWindow }?
            .rootViewController
    }
    #endif
}
