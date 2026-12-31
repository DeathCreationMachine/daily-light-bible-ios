import SwiftUI

struct TodayView: View {
    @Environment(\.l10n) private var L
    @EnvironmentObject var store: LightStore
    @State private var showJournalEditor = false
    @State private var showPaywall = false
    @State private var selectedSession: PrayerSession?
    @State private var proCardDismissed = false

    private var isEvening: Bool {
        Calendar.current.component(.hour, from: Date()) >= 20
    }
    private var devotional: Devotional { BibleData.shared.devotionalForDay() }
    private var dailyRef: VerseRef { BibleData.shared.dailyVerse() }
    private var steps: [(id: String, title: String, icon: String)] {
        [("verse", "Verse", "sunrise"), ("devotional", "Devotional", "book"),
         ("prayer", "Prayer", "hands.sparkles"), ("journal", "Journal", "pencil.line")]
    }
    private var doneCount: Int { steps.filter { store.isTodayStepDone($0.id) }.count }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header
                    flowProgress
                    if isEvening { sleepCard }
                    verseCard
                    devotionalCard
                    if showProCard { proCard }
                    prayerCard
                    journalCard
                    continueRails
                    if !isEvening { sleepCard }
                }
                .padding(20)
            }
            .background(Theme.bg)
            .navigationBarHidden(true)
            .sheet(isPresented: $showJournalEditor) {
                JournalEditorView().environmentObject(store).dailyLightLocalized(store)
            }
            .sheet(isPresented: $showPaywall) {
                PaywallView().environmentObject(store).dailyLightLocalized(store)
            }
            .sheet(item: $selectedSession) { session in
                SessionPlayerView(session: session).environmentObject(store).dailyLightLocalized(store)
            }
        }
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Wordmark()
                Text(Date(), format: .dateTime.weekday(.wide).day().month(.wide).year())
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
            }
            Spacer()
            if store.streakVisible { StreakPill(streak: store.streak) }
        }
    }

    private var flowProgress: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    SectionTitle(text: L.t("Today's rhythm"))
                    Spacer()
                    Text(L.f("%d of %d", doneCount, steps.count))
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.muted)
                }
                HStack(spacing: 8) {
                    ForEach(steps, id: \.id) { step in
                        VStack(spacing: 6) {
                            Image(systemName: store.isTodayStepDone(step.id) ? "checkmark.circle" : step.icon)
                                .foregroundStyle(store.isTodayStepDone(step.id) ? Theme.success : Theme.gold)
                            Text(L.t(step.title)).font(.caption2).foregroundStyle(Theme.muted)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                if doneCount == steps.count {
                    Text(L.t("Complete for today. Rest in it."))
                        .font(.footnote)
                        .foregroundStyle(Theme.success)
                }
            }
        }
    }

    private var verseCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle(text: L.t("Verse of the day"))
                VerseTextView(ref: dailyRef, size: store.textSize + 2)
                HStack(spacing: 16) {
                    Button(store.isTodayStepDone("verse") ? L.t("Received") : L.t("Receive this verse")) {
                        store.completeTodayStep("verse")
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.gold)
                    ShareLink(item: "\(BibleData.shared.verseText(dailyRef)) — \(BibleData.shared.refLabel(dailyRef))") {
                        Label(L.t("Share"), systemImage: "square.and.arrow.up")
                            .font(.subheadline.weight(.semibold))
                    }
                    .foregroundStyle(Theme.gold)
                }
            }
        }
    }

    private var devotionalCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    SectionTitle(text: "\(L.t("Daily devotional")) · \(L.t(devotional.theme))")
                    Spacer()
                    ProBadge(isFree: true)
                }
                Text(devotional.title).font(.display(22)).foregroundStyle(Theme.ink)
                VerseTextView(ref: VerseRef.parse(devotional.ref), size: store.textSize)
                Text(devotional.reflection)
                    .foregroundStyle(Theme.ink)
                    .lineSpacing(store.lineSpacing)
                Text(devotional.prayer)
                    .italic()
                    .foregroundStyle(Theme.muted)
                HStack(spacing: 16) {
                    Button {
                        if store.audio.isSpeaking {
                            store.audio.stopSpeaking()
                        } else {
                            store.audio.speak("\(devotional.title). \(BibleData.shared.verseText(VerseRef.parse(devotional.ref))) \(devotional.reflection) \(devotional.prayer)")
                        }
                    } label: {
                        Label(store.audio.isSpeaking ? L.t("Stop") : L.t("Listen"),
                              systemImage: store.audio.isSpeaking ? "stop.circle" : "play.circle")
                    }
                    Button(store.isTodayStepDone("devotional") ? L.t("Done") : L.t("Mark as read")) {
                        store.completeTodayStep("devotional")
                    }
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.gold)
            }
        }
    }

    /// Value-first paywall timing: only after today's free devotional is
    /// done, never during onboarding, at most once every 7 days, and
    /// dismissible. No hard gate on free content.
    private var showProCard: Bool {
        guard !store.isPro, !proCardDismissed,
              store.isTodayStepDone("devotional") else { return false }
        let last = UserDefaults.standard.double(forKey: "dl.proCardLastShown")
        return last == 0 || Date().timeIntervalSince1970 - last > 7 * 86400
    }

    private var proCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle(text: L.t("Enjoying Daily Light?"))
                Text(L.t("You finished today's devotional. Pro adds the human-voice Audio Bible, the full prayer and sleep library, and every reading plan."))
                    .foregroundStyle(Theme.muted)
                HStack(spacing: 16) {
                    Button(L.t("See Pro")) {
                        UserDefaults.standard.set(Date().timeIntervalSince1970,
                                                  forKey: "dl.proCardLastShown")
                        showPaywall = true
                    }
                    Button(L.t("Not today")) {
                        UserDefaults.standard.set(Date().timeIntervalSince1970,
                                                  forKey: "dl.proCardLastShown")
                        proCardDismissed = true
                    }
                    .foregroundStyle(Theme.muted)
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.gold)
            }
        }
    }

    private var suggestedSession: PrayerSession {
        if store.goals.contains("Find peace in anxiety") {
            return Content.sessions.first { $0.topic == "Anxiety" } ?? Content.sessions[0]
        }
        if store.goals.contains("Sleep better") {
            return Content.sessions.first { $0.kind == .sleep } ?? Content.sessions[0]
        }
        return Content.sessions[Calendar.current.component(.hour, from: Date()) < 12 ? 0 : 2]
    }

    private var prayerCard: some View {
        let session = suggestedSession
        return Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    SectionTitle(text: L.t("Guided prayer"))
                    Spacer()
                    ProBadge(isFree: isSessionFree(session) || store.isPro)
                }
                Text(session.title).font(.display(22)).foregroundStyle(Theme.ink)
                Text(session.description).foregroundStyle(Theme.muted)
                Button {
                    if isSessionFree(session) || store.isPro {
                        selectedSession = session
                    } else {
                        showPaywall = true
                    }
                } label: {
                    Label(L.t("Begin · 5, 10, or 15 minutes"), systemImage: "play.circle")
                        .font(.subheadline.weight(.semibold))
                }
                .foregroundStyle(Theme.gold)
            }
        }
    }

    private var journalCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle(text: L.t("Prayer journal"))
                Text(store.isTodayStepDone("journal")
                     ? L.t("You have journaled today. Your words are kept safely on this device.")
                     : L.t("What is on your heart today? A few honest lines are enough."))
                    .foregroundStyle(Theme.muted)
                Button {
                    showJournalEditor = true
                } label: {
                    Label(L.t("Write in journal"), systemImage: "pencil.line")
                        .font(.subheadline.weight(.semibold))
                }
                .foregroundStyle(Theme.gold)
            }
        }
    }

    private var sleepCard: some View {
        let session = Content.sessions.first { $0.kind == .sleep } ?? Content.sessions[0]
        return Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    SectionTitle(text: isEvening ? L.t("Tonight") : L.t("Sleep & rest"))
                    Spacer()
                    ProBadge(isFree: isSessionFree(session) || store.isPro)
                }
                Text(session.title).font(.display(22)).foregroundStyle(Theme.ink)
                Text(session.description).foregroundStyle(Theme.muted)
                Button {
                    if isSessionFree(session) || store.isPro {
                        selectedSession = session
                    } else {
                        showPaywall = true
                    }
                } label: {
                    Label(L.t("Listen before sleep"), systemImage: "moon.stars")
                        .font(.subheadline.weight(.semibold))
                }
                .foregroundStyle(Theme.gold)
            }
        }
    }

    @ViewBuilder
    private var continueRails: some View {
        if let last = store.lastRead {
            Card {
                VStack(alignment: .leading, spacing: 8) {
                    SectionTitle(text: L.t("Continue reading"))
                    Text("\(BibleData.shared.book(last.bookId)?.name ?? last.bookId) \(last.chapter)")
                        .font(.display(20))
                        .foregroundStyle(Theme.ink)
                    Text(L.t("Pick up in the Bible tab where you left off."))
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                }
            }
        }
        if let planId = store.activePlanId,
           let plan = Plans.all.first(where: { $0.id == planId }) {
            let done = store.planProgress[planId]?.count ?? 0
            Card {
                VStack(alignment: .leading, spacing: 8) {
                    SectionTitle(text: L.t("Reading plan"))
                    Text(plan.title).font(.display(20)).foregroundStyle(Theme.ink)
                    ProgressView(value: Double(done), total: Double(plan.days.count))
                        .tint(Theme.gold)
                    Text(L.f("%d of %d days complete", done, plan.days.count))
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                }
            }
        }
    }
}
