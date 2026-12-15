import AuthenticationServices
import SwiftUI

struct MoreView: View {
    @EnvironmentObject var store: LightStore
    @State private var showPaywall = false
    @State private var confirmDelete = false
    @State private var morningTime = Date()
    @State private var eveningTime = Date()

    var body: some View {
        NavigationStack {
            Form {
                profileSection
                subscriptionSection
                supportSection
                readingSection
                notificationSection
                habitSection
                aboutSection
                dangerSection
            }
            .scrollContentBackground(.hidden)
            .background(Theme.bg)
            .navigationTitle("More")
            .sheet(isPresented: $showPaywall) {
                PaywallView().environmentObject(store)
            }
            .confirmationDialog("Delete all your data?",
                                isPresented: $confirmDelete,
                                titleVisibility: .visible) {
                Button("Delete everything", role: .destructive) {
                    store.deleteAllData()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Bookmarks, highlights, notes, journal entries, progress, and settings on this device will be removed. Your subscription is managed by Apple and is not affected.")
            }
            .onAppear {
                morningTime = Calendar.current.date(
                    bySettingHour: store.morningHour, minute: store.morningMinute, second: 0, of: Date()) ?? Date()
                eveningTime = Calendar.current.date(
                    bySettingHour: store.eveningHour, minute: store.eveningMinute, second: 0, of: Date()) ?? Date()
            }
        }
    }

    private var profileSection: some View {
        Section("Profile") {
            if store.provider == "apple" {
                LabeledContent("Signed in with Apple",
                               value: store.userName?.isEmpty == false ? store.userName! : (store.userEmail ?? ""))
                Button("Sign out") {
                    store.provider = "guest"
                    store.userName = nil
                    store.userEmail = nil
                }
            } else {
                Text("You are browsing as a guest. Everything works, and your data stays on this device.")
                    .font(.footnote)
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
                    }
                }
                .frame(height: 48)
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            if !store.goals.isEmpty {
                LabeledContent("Your goals", value: store.goals.joined(separator: ", "))
            }
        }
    }

    private var subscriptionSection: some View {
        Section("Daily Light Bible Pro") {
            if store.isPro {
                Label("Pro is active — thank you.", systemImage: "checkmark.seal.fill")
                    .foregroundStyle(Theme.success)
            } else {
                Button("Upgrade to Pro — 3-day free trial") { showPaywall = true }
                    .foregroundStyle(Theme.gold)
            }
            Button("Restore purchases") {
                Task { await store.monetization.restore() }
            }
            Link("Manage subscription",
                 destination: URL(string: "https://apps.apple.com/account/subscriptions")!)
            #if DEBUG
            Toggle("Dev Pro (debug builds only)", isOn: $store.devPro)
            #endif
        }
    }

    private var supportSection: some View {
        Section {
            BlessDeveloperCard()
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
        }
        .task { await store.monetization.loadProducts() }
    }

    private var readingSection: some View {
        Section("Reading") {
            Picker("Appearance", selection: $store.appearance) {
                ForEach(AppearanceSetting.allCases, id: \.self) { option in
                    Text(option.label).tag(option)
                }
            }
            VStack(alignment: .leading) {
                Text("Scripture text size: \(Int(store.textSize))")
                Slider(value: $store.textSize, in: 15...26, step: 1)
                Text("The Lord is my shepherd; I shall not want.")
                    .font(.scripture(store.textSize))
                    .lineSpacing(store.lineSpacing)
            }
            VStack(alignment: .leading) {
                Text("Line spacing: \(Int(store.lineSpacing))")
                Slider(value: $store.lineSpacing, in: 2...12, step: 1)
            }
            LabeledContent("Translation", value: "\(BibleData.shared.translation) (public domain)")
        }
    }

    private var notificationSection: some View {
        Section("Notifications") {
            Toggle("Morning verse", isOn: $store.morningEnabled)
                .onChange(of: store.morningEnabled) { _, _ in reschedule() }
            if store.morningEnabled {
                DatePicker("Morning time", selection: $morningTime, displayedComponents: .hourAndMinute)
                    .onChange(of: morningTime) { _, value in
                        let c = Calendar.current.dateComponents([.hour, .minute], from: value)
                        store.morningHour = c.hour ?? 7
                        store.morningMinute = c.minute ?? 0
                        reschedule()
                    }
            }
            Toggle("Evening prayer", isOn: $store.eveningEnabled)
                .onChange(of: store.eveningEnabled) { _, _ in reschedule() }
            if store.eveningEnabled {
                DatePicker("Evening time", selection: $eveningTime, displayedComponents: .hourAndMinute)
                    .onChange(of: eveningTime) { _, value in
                        let c = Calendar.current.dateComponents([.hour, .minute], from: value)
                        store.eveningHour = c.hour ?? 21
                        store.eveningMinute = c.minute ?? 0
                        reschedule()
                    }
            }
        }
    }

    private func reschedule() {
        NotificationManager.requestAuthorization()
        NotificationManager.reschedule(store: store)
    }

    private var habitSection: some View {
        Section("Habit") {
            if store.streakVisible {
                LabeledContent("Current streak", value: "\(store.streak) day\(store.streak == 1 ? "" : "s")")
            }
            Toggle("Show streak", isOn: $store.streakVisible)
            Text("Your streak works fully offline. Miss a day and a grace day repairs it once a week — showing up matters more than perfection.")
                .font(.footnote)
                .foregroundStyle(Theme.muted)
            Toggle("Background music in sessions", isOn: $store.backgroundMusic)
        }
    }

    private var aboutSection: some View {
        Section("About") {
            Link("Privacy Policy",
                 destination: URL(string: "https://example.com/daily-light-bible/privacy")!)
            Link("Terms of Use",
                 destination: URL(string: "https://example.com/daily-light-bible/terms")!)
            LabeledContent("Version", value: "1.0.0")
            Text("Scripture: World English Bible, public domain. Audio Bible: World English Bible read by Winfred W. Henson (public domain, via eBible.org). Devotionals, prayers, and stories are original to Daily Light Bible.")
                .font(.footnote)
                .foregroundStyle(Theme.muted)
        }
    }

    private var dangerSection: some View {
        Section {
            Button("Delete all my data", role: .destructive) {
                confirmDelete = true
            }
        }
    }
}
