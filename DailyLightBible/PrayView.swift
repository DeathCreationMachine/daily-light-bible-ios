import SwiftUI

struct PrayView: View {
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
            .navigationTitle("Pray")
            .sheet(item: $selectedSession) { session in
                SessionPlayerView(session: session).environmentObject(store)
            }
            .sheet(isPresented: $showPaywall) {
                PaywallView().environmentObject(store)
            }
            .sheet(isPresented: $showJournalEditor) {
                JournalEditorView().environmentObject(store)
            }
        }
    }

    private func kindTitle(_ kind: SessionKind) -> String {
        switch kind {
        case .prayer: return "Guided prayer"
        case .meditation: return "Christian meditation"
        case .sleep: return "Sleep stories & night prayer"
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
            Text(title)
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 14)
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
                        Text(session.topic)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.gold)
                        Spacer()
                        ProBadge(isFree: free)
                    }
                    Text(session.title).font(.display(20)).foregroundStyle(Theme.ink)
                    Text(session.description).font(.subheadline).foregroundStyle(Theme.muted)
                    HStack(spacing: 6) {
                        Image(systemName: "play.circle.fill")
                        Text("5 · 10 · 15 min")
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
                SectionTitle(text: "Prayer journal")
                Spacer()
                Button {
                    showJournalEditor = true
                } label: {
                    Label("New entry", systemImage: "plus.circle.fill")
                        .font(.subheadline.weight(.semibold))
                }
                .foregroundStyle(Theme.gold)
            }
            if store.journal.isEmpty {
                Card {
                    Text("Your prayers, gratitudes, and answered prayers will live here — private, on this device.")
                        .foregroundStyle(Theme.muted)
                }
            }
            ForEach(store.journal) { entry in
                Card {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(entry.title).font(.headline).foregroundStyle(Theme.ink)
                            Spacer()
                            Text(entry.category)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Theme.gold)
                        }
                        Text(entry.body).foregroundStyle(Theme.ink)
                        HStack {
                            Button {
                                store.toggleAnswered(entry)
                            } label: {
                                Label(entry.answered ? "Answered ✓" : "Mark answered",
                                      systemImage: entry.answered ? "checkmark.seal.fill" : "seal")
                                    .font(.footnote.weight(.semibold))
                            }
                            .foregroundStyle(entry.answered ? Theme.success : Theme.gold)
                            Spacer()
                            Text(entry.createdAt.formatted(date: .abbreviated, time: .omitted))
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
