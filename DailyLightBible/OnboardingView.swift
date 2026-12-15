import AuthenticationServices
import SwiftUI

struct OnboardingView: View {
    @EnvironmentObject var store: LightStore
    @State private var step = 0
    @State private var showPaywall = false
    @State private var reminderTime = Calendar.current.date(bySettingHour: 7, minute: 0, second: 0, of: Date()) ?? Date()

    var body: some View {
        VStack(spacing: 24) {
            HStack {
                Wordmark()
                Spacer()
                if step < 4 {
                    Button("Skip") { finish() }
                        .foregroundStyle(Theme.muted)
                }
            }
            ProgressView(value: Double(step + 1), total: 5)
                .tint(Theme.gold)

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    switch step {
                    case 0: welcome
                    case 1: goals
                    case 2: reminder
                    case 3: proIntro
                    default: signIn
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            PrimaryButton(title: step == 4 ? "Begin" : "Continue") {
                if step < 4 { step += 1 } else { finish() }
            }
        }
        .padding(24)
        .background(Theme.bg)
        .sheet(isPresented: $showPaywall) {
            PaywallView().environmentObject(store)
        }
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Begin each day in the Light.")
                .font(.display(32))
                .foregroundStyle(Theme.ink)
            Text("The full Bible, a daily verse and devotional, guided prayer, worship, and sleep stories — in one calm place.")
                .foregroundStyle(Theme.muted)
            Card { VerseTextView(ref: BibleData.shared.dailyVerse()) }
        }
    }

    private var goals: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("What are you hoping for?")
                .font(.display(28))
                .foregroundStyle(Theme.ink)
            Text("Choose any that fit. We will shape your Today page around them.")
                .foregroundStyle(Theme.muted)
            ForEach(goalOptions, id: \.self) { goal in
                Button {
                    if store.goals.contains(goal) {
                        store.goals.removeAll { $0 == goal }
                    } else {
                        store.goals.append(goal)
                    }
                } label: {
                    HStack {
                        Text(goal).foregroundStyle(Theme.ink)
                        Spacer()
                        Image(systemName: store.goals.contains(goal) ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(Theme.gold)
                    }
                    .padding(14)
                    .background(Theme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.line, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var reminder: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("A verse to wake up to")
                .font(.display(28))
                .foregroundStyle(Theme.ink)
            Text("We can send your daily verse each morning, and a gentle evening prayer reminder. Change or turn them off anytime in Settings.")
                .foregroundStyle(Theme.muted)
            DatePicker("Morning verse", selection: $reminderTime, displayedComponents: .hourAndMinute)
                .foregroundStyle(Theme.ink)
            Toggle("Morning verse notification", isOn: $store.morningEnabled)
            Toggle("Evening prayer notification", isOn: $store.eveningEnabled)
        }
    }

    private var proIntro: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Go deeper with Pro")
                .font(.display(28))
                .foregroundStyle(Theme.ink)
            Text("The Bible, daily verse, and devotional are free forever. Pro unlocks the full prayer, sleep, and course library, every reading plan, the human-voice Audio Bible (real narration, not a robot), and unlimited notes — $39.99/year or $5.99/month after a 3-day free trial.")
                .foregroundStyle(Theme.muted)
            Button("See Pro plans") { showPaywall = true }
                .font(.headline)
                .foregroundStyle(Theme.gold)
            Text("No pressure — you can explore free first and upgrade anytime.")
                .font(.footnote)
                .foregroundStyle(Theme.muted)
        }
    }

    private var signIn: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Make it yours")
                .font(.display(28))
                .foregroundStyle(Theme.ink)
            Text("Sign in with Apple to keep your profile, or continue as a guest — everything works either way, and your data stays on this device.")
                .foregroundStyle(Theme.muted)
            SignInWithAppleButton(.signIn) { request in
                request.requestedScopes = [.fullName, .email]
            } onCompletion: { result in
                if case .success(let auth) = result,
                   let credential = auth.credential as? ASAuthorizationAppleIDCredential {
                    store.provider = "apple"
                    store.userEmail = credential.email
                    if let name = credential.fullName {
                        store.userName = [name.givenName, name.familyName]
                            .compactMap { $0 }.joined(separator: " ")
                    }
                    finish()
                }
            }
            .frame(height: 50)
            .clipShape(RoundedRectangle(cornerRadius: 14))
            Button("Continue as guest") {
                store.provider = "guest"
                finish()
            }
            .font(.headline)
            .foregroundStyle(Theme.gold)
        }
    }

    private func finish() {
        let comps = Calendar.current.dateComponents([.hour, .minute], from: reminderTime)
        store.morningHour = comps.hour ?? 7
        store.morningMinute = comps.minute ?? 0
        if store.provider == nil { store.provider = "guest" }
        store.onboarded = true
        NotificationManager.requestAuthorization()
        NotificationManager.reschedule(store: store)
        store.recordActivity()
    }
}
