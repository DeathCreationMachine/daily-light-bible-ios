import SwiftUI

struct OnboardingView: View {
    @Environment(\.l10n) private var L
    @EnvironmentObject var store: LightStore
    @State private var step = 0
    @State private var reminderTime = Calendar.current.date(bySettingHour: 7, minute: 0, second: 0, of: Date()) ?? Date()

    var body: some View {
        VStack(spacing: 24) {
            HStack {
                Wordmark()
                Spacer()
                if step < 4 {
                    Button(L.t("Skip")) { finish() }
                        .foregroundStyle(Theme.muted)
                }
            }
            ProgressView(value: Double(step + 1), total: 5)
                .tint(Theme.gold)

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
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

            PrimaryButton(title: step == 4 ? L.t("Begin") : L.t("Continue")) {
                if step < 4 { step += 1 } else { finish() }
            }
        }
        .padding(24)
        .background(Theme.bg)
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(L.t("Begin each day in the light"))
                .font(.display(32))
                .foregroundStyle(Theme.ink)
            Text(L.t("The full Bible, a daily verse and devotional, guided prayer, worship, and sleep stories — in one calm place."))
                .foregroundStyle(Theme.muted)
            Card { VerseTextView(ref: BibleData.shared.dailyVerse()) }
        }
    }

    private var goals: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(L.t("What are you hoping for?"))
                .font(.display(28))
                .foregroundStyle(Theme.ink)
            Text(L.t("Choose any that fit. We will shape your Today page around them."))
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
                        Text(L.t(goal)).foregroundStyle(Theme.ink)
                        Spacer()
                        Image(systemName: store.goals.contains(goal) ? "checkmark.circle" : "circle")
                            .foregroundStyle(Theme.gold)
                    }
                    .padding(16)
                    .background(Theme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.line, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var reminder: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(L.t("A verse to wake up to"))
                .font(.display(28))
                .foregroundStyle(Theme.ink)
            Text(L.t("We can send your daily verse each morning, and a gentle evening prayer reminder. Change or turn them off anytime in Settings."))
                .foregroundStyle(Theme.muted)
            DatePicker(L.t("Morning verse"), selection: $reminderTime, displayedComponents: .hourAndMinute)
                .foregroundStyle(Theme.ink)
            Toggle(L.t("Morning verse notification"), isOn: $store.morningEnabled)
            Toggle(L.t("Evening prayer notification"), isOn: $store.eveningEnabled)
        }
    }

    private var proIntro: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(L.t("Daily Light Bible Pro"))
                .font(.display(28))
                .foregroundStyle(Theme.ink)
            Text(L.t("The Bible, daily verse, and devotional are free. Pro includes the full prayer, sleep, and course library, every reading plan, the human-voice Audio Bible (real narration, not a robot), and unlimited notes — $39.99/year or $5.99/month after a 3-day free trial."))
                .foregroundStyle(Theme.muted)
            Text(L.t("You can explore free first and upgrade anytime."))
                .font(.footnote)
                .foregroundStyle(Theme.muted)
        }
    }

    private var signIn: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(L.t("Your profile"))
                .font(.display(28))
                .foregroundStyle(Theme.ink)
            Text(L.t("Sign in with Apple, Google, or email to sync your library across devices — or continue as a guest. Everything works either way."))
                .foregroundStyle(Theme.muted)
            AccountSection()
                .environmentObject(store)
            Button(L.t("Continue as guest")) {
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
