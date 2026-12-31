import SwiftUI

struct PrayView: View {
    @Environment(\.l10n) private var L
    @EnvironmentObject var store: LightStore
    @State private var topic: String?
    @State private var selectedSession: PrayerSession?
    @State private var showPaywall = false
    @State private var showJournalEditor = false

    private var filtered: [PrayerSession] {
        guard let topic else { return Content.sessions }
        return Content.sessions.filter { $0.topic == topic }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    topicChips
                    ForEach([SessionKind.prayer, .meditation, .sleep], id: \.self) { kind in
                        let items = filtered.filter { $0.kind == kind }
                        if !items.isEmpty {
                            VStack(alignment: .leading, spacing: 12) {
                                SectionTitle(text: kindTitle(kind))
                                ForEach(items) { session in
                                    sessionCard(session)
                                }
                            }
                        }
                    }
                    journalSection
                }
                .padding(20)
            }
            .background(Theme.bg)
            .navigationTitle(L.t("Pray"))
            .sheet(item: $selectedSession) { session in
                SessionPlayerView(session: session).environmentObject(store).dailyLightLocalized(store)
            }
            .sheet(isPresented: $showPaywall) {
                PaywallView().environmentObject(store).dailyLightLocalized(store)
            }
            .sheet(isPresented: $showJournalEditor) {
                JournalEditorView().environmentObject(store).dailyLightLocalized(store)
            }
        }
    }

    private func kindTitle(_ kind: SessionKind) -> String {
        switch kind {
        case .prayer: return L.t("Guided prayer")
        case .meditation: return L.t("Christian meditation")
        case .sleep: return L.t("Sleep stories & night prayer")
        }
    }

    private var topicChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip(title: "All", selected: topic == nil) { topic = nil }
                ForEach(Content.topics, id: \.self) { t in
                    chip(title: t, selected: topic == t) { topic = topic == t ? nil : t }
                }
            }
        }
    }

    private func chip(title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(L.t(title))
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(selected ? Theme.navy : Theme.surface)
                .foregroundStyle(selected ? Theme.navyInk : Theme.ink)
                .clipShape(Capsule())
                .overlay(Capsule().stroke(Theme.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func sessionCard(_ session: PrayerSession) -> some View {
        let free = isSessionFree(session) || store.isPro
        return Button {
            if free { selectedSession = session } else { showPaywall = true }
        } label: {
            Card {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(L.t(session.topic))
                            .font(.caption.weight(.medium))
                            .foregroundStyle(Theme.muted)
                        Spacer()
                        ProBadge(isFree: free)
                    }
                    Text(session.title).font(.display(20)).foregroundStyle(Theme.ink)
                    Text(session.description).font(.subheadline).foregroundStyle(Theme.muted)
                    HStack(spacing: 6) {
                        Image(systemName: "play.circle")
                        Text(L.t("5 · 10 · 15 min"))
                            .font(.footnote.weight(.semibold))
                        if store.favorites.contains(session.id) {
                            Image(systemName: "heart.fill").font(.footnote)
                        }
                    }
                    .foregroundStyle(Theme.gold)
                }
            }
        }
        .buttonStyle(.plain)
    }

    private var journalSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                SectionTitle(text: L.t("Prayer journal"))
                Spacer()
                Button {
                    showJournalEditor = true
                } label: {
                    Label(L.t("New entry"), systemImage: "plus.circle")
                        .font(.subheadline.weight(.semibold))
                }
                .foregroundStyle(Theme.gold)
            }
            if store.journal.isEmpty {
                Card {
                    Text(L.t("Your prayers, gratitudes, and answered prayers will live here — private, on this device."))
                        .foregroundStyle(Theme.muted)
                }
            }
            ForEach(store.journal) { entry in
                Card {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(entry.title).font(.headline).foregroundStyle(Theme.ink)
                            Spacer()
                            Text(L.t(entry.category))
                                .font(.caption.weight(.medium))
                                .foregroundStyle(Theme.muted)
                        }
                        Text(entry.body).foregroundStyle(Theme.ink)
                        HStack {
                            Button {
                                store.toggleAnswered(entry)
                            } label: {
                                Label(entry.answered ? L.t("Answered") : L.t("Mark answered"),
                                      systemImage: entry.answered ? "checkmark.seal" : "seal")
                                    .font(.footnote.weight(.semibold))
                            }
                            .foregroundStyle(entry.answered ? Theme.success : Theme.gold)
                            Spacer()
                            Text(entry.createdAt, format: .dateTime.day().month(.abbreviated).year())
                                .font(.caption)
                                .foregroundStyle(Theme.muted)
                            Button(role: .destructive) {
                                store.deleteJournal(entry)
                            } label: {
                                Image(systemName: "trash").font(.footnote)
                            }
                        }
                    }
                }
            }
        }
    }
}
