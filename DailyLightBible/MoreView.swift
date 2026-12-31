import SwiftUI

struct MoreView: View {
    @Environment(\.l10n) private var L
    @EnvironmentObject var store: LightStore
    @State private var showPaywall = false
    @State private var confirmDelete = false
    @State private var morningTime = Date()
    @State private var eveningTime = Date()

    var body: some View {
        NavigationStack {
            Form {
                profileSection
                languageSection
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
            .navigationTitle(L.t("More"))
            .sheet(isPresented: $showPaywall) {
                PaywallView().environmentObject(store).dailyLightLocalized(store)
            }
            .confirmationDialog(L.t("Delete all your data?"),
                                isPresented: $confirmDelete,
                                titleVisibility: .visible) {
                Button(L.t("Delete everything"), role: .destructive) {
                    store.deleteAllData()
                }
                Button(L.t("Cancel"), role: .cancel) {}
            } message: {
                Text(L.t("Bookmarks, highlights, notes, journal entries, progress, and settings on this device will be removed. Your subscription is managed by Apple and is not affected."))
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
        Section(L.t("Profile")) {
            AccountSection()
                .environmentObject(store)
            if !store.goals.isEmpty {
                LabeledContent(L.t("Your goals"), value: store.goals.map { L.t($0) }.joined(separator: ", "))
            }
        }
    }

    private var languageSection: some View {
        Section(L.t("Language")) {
            Picker(L.t("Language"), selection: $store.languagePref) {
                Text(L.t("System")).tag(LanguagePref.system)
                Text(L.t("English")).tag(LanguagePref.english)
                Text(L.t("Arabic")).tag(LanguagePref.arabic)
            }
            Text(L.t("Interface language. Bible text, devotionals, and prayers remain in English."))
                .font(.footnote)
                .foregroundStyle(Theme.muted)
        }
    }

    private var subscriptionSection: some View {
        Section(L.t("Daily Light Bible Pro")) {
            if store.isPro {
                Label(L.t("Pro is active. Thank you"), systemImage: "checkmark.seal")
                    .foregroundStyle(Theme.success)
            } else {
                Button(L.t("Upgrade to Pro — 3-day free trial")) { showPaywall = true }
                    .foregroundStyle(Theme.gold)
            }
            Button(L.t("Restore purchases")) {
                Task { await store.monetization.restore() }
            }
            Link(L.t("Manage subscription"),
                 destination: URL(string: "https://apps.apple.com/account/subscriptions")!)
            #if DEBUG
            Toggle(L.t("Dev Pro (debug builds only)"), isOn: $store.devPro)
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
        Section(L.t("Reading")) {
            Picker(L.t("Appearance"), selection: $store.appearance) {
                ForEach(AppearanceSetting.allCases, id: \.self) { option in
                    Text(L.t(option.label)).tag(option)
                }
            }
            VStack(alignment: .leading) {
                Text(L.f("Scripture text size: %d", Int(store.textSize)))
                Slider(value: $store.textSize, in: 15...26, step: 1)
                Text("The Lord is my shepherd; I shall not want.")
                    .font(.scripture(store.textSize))
                    .lineSpacing(store.lineSpacing)
            }
            VStack(alignment: .leading) {
                Text(L.f("Line spacing: %d", Int(store.lineSpacing)))
                Slider(value: $store.lineSpacing, in: 2...12, step: 1)
            }
            LabeledContent(L.t("Translation"), value: L.f("%@ (public domain)", BibleData.shared.translation))
        }
    }

    private var notificationSection: some View {
        Section(L.t("Notifications")) {
            Toggle(L.t("Morning verse"), isOn: $store.morningEnabled)
                .onChange(of: store.morningEnabled) { _, _ in reschedule() }
            if store.morningEnabled {
                DatePicker(L.t("Morning time"), selection: $morningTime, displayedComponents: .hourAndMinute)
                    .onChange(of: morningTime) { _, value in
                        let c = Calendar.current.dateComponents([.hour, .minute], from: value)
                        store.morningHour = c.hour ?? 7
                        store.morningMinute = c.minute ?? 0
                        reschedule()
                    }
            }
            Toggle(L.t("Evening prayer"), isOn: $store.eveningEnabled)
                .onChange(of: store.eveningEnabled) { _, _ in reschedule() }
            if store.eveningEnabled {
                DatePicker(L.t("Evening time"), selection: $eveningTime, displayedComponents: .hourAndMinute)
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
        Section(L.t("Habit")) {
            if store.streakVisible {
                LabeledContent(L.t("Current streak"), value: L.f("%d day(s)", store.streak))
            }
            Toggle(L.t("Show streak"), isOn: $store.streakVisible)
            Text(L.t("Your streak works fully offline. Miss a day and a grace day repairs it once a week — showing up matters more than perfection."))
                .font(.footnote)
                .foregroundStyle(Theme.muted)
            Toggle(L.t("Background music in sessions"), isOn: $store.backgroundMusic)
        }
    }

    private var aboutSection: some View {
        Section(L.t("About")) {
            Link(L.t("Privacy Policy"),
                 destination: URL(string: "https://deathcreationmachine.github.io/daily-light-bible/privacy.html")!)
            Link(L.t("Terms of Use"),
                 destination: URL(string: "https://deathcreationmachine.github.io/daily-light-bible/terms.html")!)
            LabeledContent(L.t("Version"), value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")
            Text(L.t("Scripture: World English Bible, public domain. Audio Bible: World English Bible read by Winfred W. Henson (public domain, via eBible.org). Worship: historic public-domain hymn recordings via Internet Archive. Devotionals, prayers, and stories are original to Daily Light Bible."))
                .font(.footnote)
                .foregroundStyle(Theme.muted)
        }
    }

    private var dangerSection: some View {
        Section {
            Button(L.t("Delete all my data"), role: .destructive) {
                confirmDelete = true
            }
        }
    }
}
