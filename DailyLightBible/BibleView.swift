import SwiftUI

struct BibleView: View {
    @Environment(\.l10n) private var L
    @EnvironmentObject var store: LightStore
    @State private var query = ""
    @State private var hits: [SearchHit] = []
    @State private var searching = false
    @State private var path: [VerseRef] = []

    var body: some View {
        NavigationStack(path: $path) {
            List {
                Section {
                    NavigationLink {
                        SavedView(path: $path).environmentObject(store)
                    } label: {
                        Label(L.t("Saved — bookmarks, highlights, notes"), systemImage: "bookmark")
                    }
                    if let last = store.lastRead {
                        Button {
                            path = [VerseRef(bookId: last.bookId, chapter: last.chapter, verse: 1)]
                        } label: {
                            Label(L.f("Continue: %@ %d", BibleData.shared.book(last.bookId)?.name ?? last.bookId, last.chapter),
                                  systemImage: "arrow.uturn.forward")
                        }
                    }
                }
                if searching {
                    Section(L.t("Search results")) {
                        if hits.isEmpty {
                            Text(L.t("No verses found. Try at least 3 letters."))
                                .foregroundStyle(Theme.muted)
                        }
                        ForEach(hits) { hit in
                            Button { path = [hit.ref] } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(BibleData.shared.refLabel(hit.ref))
                                        .font(.footnote.weight(.semibold))
                                        .foregroundStyle(Theme.gold)
                                    Text(hit.text)
                                        .font(.scripture(16))
                                        .foregroundStyle(Theme.ink)
                                        .lineLimit(3)
                                }
                            }
                        }
                    }
                } else {
                    bookSection(title: "Old Testament", testament: "OT")
                    bookSection(title: "New Testament", testament: "NT")
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Theme.bg)
            .navigationTitle(L.t("Bible"))
            .searchable(text: $query, prompt: L.t("Search verses — try “mercy”"))
            .onSubmit(of: .search) { runSearch() }
            .onChange(of: query) { _, value in
                if value.isEmpty { searching = false; hits = [] }
            }
            .navigationDestination(for: VerseRef.self) { ref in
                ReaderView(initialRef: ref).environmentObject(store)
            }
        }
    }

    private func runSearch() {
        searching = true
        let q = query
        Task.detached(priority: .userInitiated) {
            let results = BibleData.shared.search(q)
            await MainActor.run { hits = results }
        }
    }

    private func bookSection(title: String, testament: String) -> some View {
        Section(L.t(title)) {
            ForEach(BibleData.shared.books.filter { $0.testament == testament }) { book in
                NavigationLink {
                    ChapterGridView(book: book, path: $path).environmentObject(store)
                } label: {
                    HStack {
                        Text(book.name).foregroundStyle(Theme.ink)
                        Spacer()
                        Text(L.f("%d chapters", book.chapters.count))
                            .font(.footnote)
                            .foregroundStyle(Theme.muted)
                    }
                }
            }
        }
    }
}

struct ChapterGridView: View {
    @Environment(\.l10n) private var L
    @EnvironmentObject var store: LightStore
    let book: BibleBook
    @Binding var path: [VerseRef]

    var body: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 56), spacing: 12)], spacing: 12) {
                ForEach(1...book.chapters.count, id: \.self) { chapter in
                    Button {
                        path = [VerseRef(bookId: book.id, chapter: chapter, verse: 1)]
                    } label: {
                        Text("\(chapter)")
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(Theme.surface)
                            .foregroundStyle(Theme.ink)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.line, lineWidth: 1))
                    }
                }
            }
            .padding(20)
        }
        .background(Theme.bg)
        .navigationTitle(book.name)
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct ReaderView: View {
    @Environment(\.l10n) private var L
    @EnvironmentObject var store: LightStore
    let initialRef: VerseRef
    var showsCloseButton = false
    @Environment(\.dismiss) var dismiss
    @State private var bookId: String
    @State private var chapter: Int
    @State private var selectedVerse: VerseRef?
    @State private var showPaywall = false

    init(initialRef: VerseRef, showsCloseButton: Bool = false) {
        self.initialRef = initialRef
        self.showsCloseButton = showsCloseButton
        _bookId = State(initialValue: initialRef.bookId)
        _chapter = State(initialValue: initialRef.chapter)
    }

    private var book: BibleBook? { BibleData.shared.book(bookId) }
    private var verses: [String] { BibleData.shared.chapterVerses(bookId: bookId, chapter: chapter) }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    ForEach(Array(verses.enumerated()), id: \.offset) { index, text in
                        verseRow(number: index + 1, text: text)
                            .id(index + 1)
                    }
                    chapterNav
                }
                .padding(20)
            }
            .onAppear {
                store.lastRead = VerseRef(bookId: bookId, chapter: chapter, verse: initialRef.verse)
                if initialRef.verse > 1 {
                    proxy.scrollTo(initialRef.verse, anchor: .center)
                }
            }
        }
        .background(Theme.bg)
        .navigationTitle("\(book?.name ?? bookId) \(chapter)")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if showsCloseButton {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L.t("Close")) { dismiss() }
                }
            }
        }
        .sheet(item: $selectedVerse) { ref in
            VerseActionsView(ref: ref).environmentObject(store)
        }
        .sheet(isPresented: $showPaywall) {
            PaywallView().environmentObject(store).dailyLightLocalized(store)
        }
    }

    private var chapterRefKey: String { "\(bookId).\(chapter)" }
    private var isThisChapterAudio: Bool { store.audio.chapterAudioRef == chapterRefKey }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(book?.name ?? bookId) \(chapter)")
                    .font(.display(26))
                    .foregroundStyle(Theme.ink)
                Text(BibleData.shared.translation)
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
            }
            Spacer()
            Button {
                if store.isPro {
                    if isThisChapterAudio, store.audio.isSpeaking {
                        // Text-to-speech fallback is playing; stop it.
                        store.audio.stopSpeaking()
                        store.audio.stopChapterAudio()
                    } else if isThisChapterAudio {
                        store.audio.toggleChapterAudio()
                    } else if let url = BibleData.shared.humanAudioURL(bookId: bookId, chapter: chapter) {
                        store.audio.onNextChapter = { goToNextChapterAndPlay() }
                        store.audio.playChapterAudio(
                            url: url,
                            title: "\(book?.name ?? bookId) \(chapter) · Winfred W. Henson",
                            refKey: chapterRefKey,
                            fallbackText: verses.joined(separator: " "))
                        store.recordActivity()
                    } else {
                        // No verified human recording for this book; TTS,
                        // announced in the header, never silent.
                        store.audio.speakChapterFallback(
                            refKey: chapterRefKey,
                            text: verses.joined(separator: " "))
                        store.recordActivity()
                    }
                } else {
                    showPaywall = true
                }
            } label: {
                VStack(spacing: 2) {
                    Image(systemName: listenIcon)
                        .font(.title2)
                    Text(L.t(listenLabel))
                        .font(.caption2)
                }
                .foregroundStyle(Theme.gold)
            }
        }
        if isThisChapterAudio, let title = store.audio.chapterAudioTitle {
            Label(store.audio.isChapterLoading ? L.t("Loading narration…") : title,
                  systemImage: "waveform")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.gold)
        }
        if isThisChapterAudio, let notice = store.audio.chapterNotice {
            Label(notice, systemImage: "speaker.wave.2")
                .font(.footnote)
                .foregroundStyle(Theme.muted)
        }
        if isThisChapterAudio, store.audio.chapterDuration > 0 {
            chapterAudioControls
        }
        }
    }

    private var chapterAudioControls: some View {
        VStack(spacing: 8) {
            Slider(
                value: Binding(
                    get: { store.audio.chapterPosition },
                    set: { store.audio.seekChapter(to: $0) }),
                in: 0...max(store.audio.chapterDuration, 1))
            .tint(Theme.gold)
            HStack(spacing: 20) {
                Text(timeLabel(store.audio.chapterPosition))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(Theme.muted)
                Button { store.audio.skipChapter(by: -15) } label: {
                    Image(systemName: "gobackward.15")
                }
                Button { store.audio.toggleChapterAudio() } label: {
                    Image(systemName: store.audio.isChapterPlaying
                          ? "pause.circle.fill" : "play.circle.fill")
                        .font(.title2)
                }
                Button { store.audio.skipChapter(by: 15) } label: {
                    Image(systemName: "goforward.15")
                }
                if chapter < (book?.chapters.count ?? chapter) {
                    Button { goToNextChapterAndPlay() } label: {
                        Image(systemName: "forward.end")
                    }
                }
                Menu {
                    ForEach([Float(0.75), 1.0, 1.25, 1.5, 2.0], id: \.self) { rate in
                        Button {
                            store.audio.setChapterRate(rate)
                        } label: {
                            if store.audio.chapterRate == rate {
                                Label(rateLabel(rate), systemImage: "checkmark")
                            } else {
                                Text(rateLabel(rate))
                            }
                        }
                    }
                } label: {
                    Text(rateLabel(store.audio.chapterRate))
                        .font(.caption.weight(.semibold))
                }
                Spacer()
                Text(timeLabel(store.audio.chapterDuration))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(Theme.muted)
            }
            .foregroundStyle(Theme.gold)
        }
    }

    private func rateLabel(_ rate: Float) -> String {
        rate == 1 ? "1×" : String(format: "%g×", rate)
    }

    private func timeLabel(_ seconds: Double) -> String {
        let total = Int(seconds)
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    private func goToNextChapterAndPlay() {
        guard chapter < (book?.chapters.count ?? chapter) else { return }
        chapter += 1
        store.lastRead = VerseRef(bookId: bookId, chapter: chapter, verse: 1)
        if let url = BibleData.shared.humanAudioURL(bookId: bookId, chapter: chapter) {
            store.audio.onNextChapter = { goToNextChapterAndPlay() }
            store.audio.playChapterAudio(
                url: url,
                title: "\(book?.name ?? bookId) \(chapter) · Winfred W. Henson",
                refKey: chapterRefKey,
                fallbackText: verses.joined(separator: " "))
        }
    }

    private var listenIcon: String {
        if isThisChapterAudio, store.audio.isSpeaking { return "stop.circle.fill" }
        if isThisChapterAudio, store.audio.isChapterPlaying { return "pause.circle" }
        return "play.circle"
    }

    private var listenLabel: String {
        if !store.isPro { return L.t("Audio · Pro") }
        if isThisChapterAudio, store.audio.isSpeaking { return L.t("Stop") }
        if isThisChapterAudio, store.audio.isChapterPlaying { return L.t("Pause") }
        if isThisChapterAudio { return L.t("Resume") }
        return L.t("Listen")
    }

    private func verseRow(number: Int, text: String) -> some View {
        let ref = VerseRef(bookId: bookId, chapter: chapter, verse: number)
        let highlight = store.highlights[ref.key]
        return Button { selectedVerse = ref } label: {
            HStack(alignment: .top, spacing: 12) {
                Text("\(number)")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Theme.muted)
                    .frame(width: 28, alignment: .trailing)
                Text(text.isEmpty ? "—" : text)
                    .font(.scripture(store.textSize))
                    .lineSpacing(store.lineSpacing)
                    .foregroundStyle(Theme.ink)
                    .multilineTextAlignment(.leading)
                Spacer()
                if store.bookmarks.contains(ref.key) {
                    Image(systemName: "bookmark.fill")
                        .font(.footnote)
                        .foregroundStyle(Theme.gold)
                }
            }
            .padding(.vertical, 4)
            .padding(.horizontal, 8)
            .background(highlight.map { Highlights.color(for: $0) } ?? Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
    }

    private var chapterNav: some View {
        HStack {
            Button {
                if chapter > 1 { chapter -= 1 }
                store.lastRead = VerseRef(bookId: bookId, chapter: chapter, verse: 1)
            } label: {
                Label(L.t("Previous"), systemImage: "chevron.left")
            }
            .disabled(chapter <= 1)
            Spacer()
            Button {
                if chapter < (book?.chapters.count ?? 1) { chapter += 1 }
                store.lastRead = VerseRef(bookId: bookId, chapter: chapter, verse: 1)
                store.recordActivity()
            } label: {
                Label(L.t("Next"), systemImage: "chevron.right")
            }
            .disabled(chapter >= (book?.chapters.count ?? 1))
        }
        .foregroundStyle(Theme.gold)
        .padding(.top, 8)
    }
}

struct VerseActionsView: View {
    @Environment(\.l10n) private var L
    @EnvironmentObject var store: LightStore
    @Environment(\.dismiss) var dismiss
    let ref: VerseRef
    @State private var noteText = ""
    @State private var showPaywall = false
    @State private var limitMessage: String?
    @State private var imageURL: URL?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Card { VerseTextView(ref: ref, size: store.textSize + 1) }

                    SectionTitle(text: L.t("Highlight"))
                    HStack(spacing: 12) {
                        ForEach(Highlights.all) { color in
                            Button {
                                if !store.setHighlight(ref, colorId: color.id) {
                                    limitMessage = L.f("Free plan includes %d highlights. Pro makes them unlimited.", freeLimit)
                                }
                            } label: {
                                Circle()
                                    .fill(color.color)
                                    .frame(width: 38, height: 38)
                                    .overlay(Circle().stroke(
                                        store.highlights[ref.key] == color.id ? Theme.gold : Theme.line,
                                        lineWidth: store.highlights[ref.key] == color.id ? 3 : 1))
                            }
                            .accessibilityLabel(L.t(color.label))
                        }
                        Button(L.t("Clear")) { store.setHighlight(ref, colorId: nil) }
                            .foregroundStyle(Theme.muted)
                    }

                    HStack(spacing: 20) {
                        Button {
                            store.toggleBookmark(ref)
                        } label: {
                            Label(store.bookmarks.contains(ref.key) ? L.t("Bookmarked") : L.t("Bookmark"),
                                  systemImage: store.bookmarks.contains(ref.key) ? "bookmark.fill" : "bookmark")
                        }
                        Button {
                            UIPasteboard.general.string =
                                "\(BibleData.shared.verseText(ref)) — \(BibleData.shared.refLabel(ref))"
                        } label: {
                            Label(L.t("Copy"), systemImage: "doc.on.doc")
                        }
                        ShareLink(item: "\(BibleData.shared.verseText(ref)) — \(BibleData.shared.refLabel(ref))") {
                            Label(L.t("Share"), systemImage: "square.and.arrow.up")
                        }
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.gold)

                    if store.isPro {
                        if let imageURL {
                            ShareLink(item: imageURL) {
                                Label(L.t("Share verse image"), systemImage: "photo")
                                    .font(.subheadline.weight(.semibold))
                            }
                            .foregroundStyle(Theme.gold)
                        } else {
                            Button {
                                imageURL = renderVerseImage(ref)
                            } label: {
                                Label(L.t("Create verse image"), systemImage: "photo")
                                    .font(.subheadline.weight(.semibold))
                            }
                            .foregroundStyle(Theme.gold)
                        }
                    } else {
                        Button {
                            showPaywall = true
                        } label: {
                            Label(L.t("Verse image sharing · Pro"), systemImage: "photo")
                                .font(.subheadline.weight(.semibold))
                        }
                        .foregroundStyle(Theme.gold)
                    }

                    SectionTitle(text: L.t("Personal note"))
                    TextEditor(text: $noteText)
                        .frame(minHeight: 90)
                        .padding(8)
                        .background(Theme.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.line, lineWidth: 1))
                    PrimaryButton(title: L.t("Save note")) {
                        if store.addNote(ref: ref, text: noteText) {
                            dismiss()
                        } else {
                            limitMessage = L.f("Free plan includes %d notes. Pro makes them unlimited.", freeLimit)
                        }
                    }
                    .disabled(noteText.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                .padding(20)
            }
            .background(Theme.bg)
            .navigationTitle(BibleData.shared.refLabel(ref))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L.t("Close")) { dismiss() }
                }
            }
            .sheet(isPresented: $showPaywall) {
                PaywallView().environmentObject(store).dailyLightLocalized(store)
            }
            .alert(L.t("Free limit reached"),
                   isPresented: Binding(get: { limitMessage != nil },
                                         set: { if !$0 { limitMessage = nil } })) {
                Button(L.t("See Pro")) { showPaywall = true }
                Button(L.t("Not now"), role: .cancel) {}
            } message: {
                Text(limitMessage ?? "")
            }
        }
    }
}

struct SavedView: View {
    @Environment(\.l10n) private var L
    @EnvironmentObject var store: LightStore
    @Binding var path: [VerseRef]

    var body: some View {
        List {
            Section(L.t("Bookmarks")) {
                if store.bookmarks.isEmpty {
                    Text(L.t("Tap any verse to bookmark it.")).foregroundStyle(Theme.muted)
                }
                ForEach(store.bookmarks.sorted(), id: \.self) { key in
                    savedRow(ref: VerseRef.parse(key))
                }
            }
            Section(L.t("Highlights")) {
                if store.highlights.isEmpty {
                    Text(L.t("Highlights you add will appear here.")).foregroundStyle(Theme.muted)
                }
                ForEach(store.highlights.keys.sorted(), id: \.self) { key in
                    savedRow(ref: VerseRef.parse(key))
                }
            }
            Section(L.t("Notes")) {
                if store.notes.isEmpty {
                    Text(L.t("Your verse notes will appear here.")).foregroundStyle(Theme.muted)
                }
                ForEach(store.notes) { note in
                    VStack(alignment: .leading, spacing: 4) {
                        savedRow(ref: note.ref)
                        Text(note.text).font(.footnote).foregroundStyle(Theme.muted)
                    }
                    .swipeActions {
                        Button(L.t("Delete"), role: .destructive) { store.deleteNote(note) }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Theme.bg)
        .navigationTitle(L.t("Saved"))
    }

    private func savedRow(ref: VerseRef) -> some View {
        Button { path = [ref] } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(BibleData.shared.refLabel(ref))
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.gold)
                Text(BibleData.shared.verseText(ref))
                    .font(.scripture(16))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(2)
            }
        }
    }
}
