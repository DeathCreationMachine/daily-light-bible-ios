import SwiftUI

struct SessionPlayerView: View {
    @Environment(\.l10n) private var L
    @EnvironmentObject var store: LightStore
    @Environment(\.dismiss) var dismiss
    let session: PrayerSession

    @State private var minutes = 10
    @State private var stepIndex = 0
    @State private var secondsLeft = 0
    @State private var running = false
    @State private var finished = false
    @State private var listen = true
    @State private var sleepTimerMinutes = 0
    @State private var showJournal = false

    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
    private var stepSeconds: Int { max(minutes * 60 / max(session.steps.count, 1), 5) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    SectionTitle(text: "\(L.t(session.kind.rawValue.capitalized)) · \(L.t(session.topic))")
                    Text(session.title).font(.display(28)).foregroundStyle(Theme.ink)
                    Text(session.description).foregroundStyle(Theme.muted)
                    Card { VerseTextView(ref: VerseRef.parse(session.ref), size: store.textSize) }

                    if finished {
                        Card {
                            VStack(alignment: .leading, spacing: 12) {
                                Text(L.t("Amen")).font(.display(24)).foregroundStyle(Theme.ink)
                                Text(L.t("Take a moment to write what you sensed, asked, or received."))
                                    .foregroundStyle(Theme.muted)
                                PrimaryButton(title: L.t("Journal about this prayer")) { showJournal = true }
                                Button(L.t("Close")) { dismiss() }
                                    .foregroundStyle(Theme.gold)
                            }
                        }
                    } else {
                        lengthPicker
                        Card {
                            VStack(alignment: .leading, spacing: 12) {
                                Text(L.f("Step %d of %d", stepIndex + 1, session.steps.count))
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(Theme.gold)
                                Text(session.steps[stepIndex])
                                    .font(.scripture(store.textSize + 1))
                                    .lineSpacing(store.lineSpacing)
                                    .foregroundStyle(Theme.ink)
                                ProgressView(value: Double(stepIndex), total: Double(session.steps.count))
                                    .tint(Theme.gold)
                                if running {
                                    Text(timeLabel)
                                        .font(.footnote.monospacedDigit())
                                        .foregroundStyle(Theme.muted)
                                }
                            }
                        }
                        controls
                        toggles
                    }
                }
                .padding(20)
            }
            .background(Theme.bg)
            .navigationTitle(session.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L.t("Close")) { stopAll(); dismiss() }
                }
            }
            .sheet(isPresented: $showJournal) {
                JournalEditorView(prefillTitle: session.title).environmentObject(store)
            }
            .onReceive(timer) { _ in tick() }
            .onDisappear { stopAll() }
        }
    }

    private var timeLabel: String {
        let total = secondsLeft + (session.steps.count - stepIndex - 1) * stepSeconds
        return String(format: L.t("%d:%02d remaining"), total / 60, total % 60)
    }

    private var lengthPicker: some View {
        Picker(L.t("Length"), selection: $minutes) {
            Text(L.t("5 min")).tag(5)
            Text(L.t("10 min")).tag(10)
            Text(L.t("15 min")).tag(15)
        }
        .pickerStyle(.segmented)
        .disabled(running)
    }

    private var controls: some View {
        HStack(spacing: 16) {
            Button {
                if running { pause() } else { start() }
            } label: {
                Label(running ? L.t("Pause") : L.t("Begin"), systemImage: running ? "pause.circle" : "play.circle")
                    .font(.headline)
            }
            .foregroundStyle(Theme.gold)
            Button(L.t("Next step")) { advance() }
                .foregroundStyle(Theme.gold)
            Spacer()
            Button {
                store.toggleFavorite(session.id)
            } label: {
                Image(systemName: store.favorites.contains(session.id) ? "heart.fill" : "heart")
                    .foregroundStyle(Theme.gold)
            }
        }
    }

    private var toggles: some View {
        VStack(spacing: 12) {
            Toggle(L.t("Listen (spoken guidance)"), isOn: $listen)
            Toggle(L.t("Background music"), isOn: $store.backgroundMusic)
                .onChange(of: store.backgroundMusic) { _, on in
                    if on && running { store.audio.startBackgroundMusic() }
                    if !on { store.audio.stopBackgroundMusic() }
                }
            if session.kind == .sleep {
                Picker(L.t("Sleep timer"), selection: $sleepTimerMinutes) {
                    Text(L.t("Off")).tag(0)
                    Text(L.t("15 min")).tag(15)
                    Text(L.t("30 min")).tag(30)
                    Text(L.t("45 min")).tag(45)
                }
                .onChange(of: sleepTimerMinutes) { _, value in
                    store.audio.setSleepTimer(minutes: value)
                }
            }
        }
        .foregroundStyle(Theme.ink)
    }

    private func start() {
        running = true
        if secondsLeft == 0 { secondsLeft = stepSeconds }
        store.lastListened = session.id
        if listen { store.audio.speak(session.steps[stepIndex]) }
        if store.backgroundMusic { store.audio.startBackgroundMusic() }
    }

    private func pause() {
        running = false
        store.audio.stopSpeaking()
        store.audio.stopBackgroundMusic()
    }

    private func tick() {
        guard running else { return }
        secondsLeft -= 1
        if secondsLeft <= 0 { advance() }
    }

    private func advance() {
        if stepIndex + 1 >= session.steps.count {
            finish()
        } else {
            stepIndex += 1
            secondsLeft = stepSeconds
            if running && listen { store.audio.speak(session.steps[stepIndex]) }
        }
    }

    private func finish() {
        running = false
        finished = true
        store.audio.stopSpeaking()
        store.audio.stopBackgroundMusic()
        store.completeTodayStep("prayer")
    }

    private func stopAll() {
        running = false
        store.audio.stopSpeaking()
        store.audio.stopBackgroundMusic()
    }
}

struct JournalEditorView: View {
    @Environment(\.l10n) private var L
    @EnvironmentObject var store: LightStore
    @Environment(\.dismiss) var dismiss
    var prefillTitle: String = ""
    @State private var title = ""
    @State private var body_ = ""
    @State private var category = "Personal"

    var body: some View {
        NavigationStack {
            Form {
                TextField(L.t("Title"), text: $title)
                Picker(L.t("Category"), selection: $category) {
                    ForEach(journalCategories, id: \.self) { Text(L.t($0)).tag($0) }
                }
                Section(L.t("Your prayer")) {
                    TextEditor(text: $body_)
                        .frame(minHeight: 160)
                }
            }
            .navigationTitle(L.t("Prayer journal"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L.t("Cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L.t("Save")) {
                        store.addJournal(title: title.isEmpty ? L.t("Untitled prayer") : title,
                                         body: body_, category: category)
                        store.completeTodayStep("journal")
                        dismiss()
                    }
                    .disabled(body_.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear { if title.isEmpty { title = prefillTitle } }
        }
    }
}
