import SwiftUI

struct LibraryView: View {
    @Environment(\.l10n) private var L
    @EnvironmentObject var store: LightStore
    @State private var showPaywall = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    plansSection
                    playlistsSection
                    coursesSection
                    devotionalsSection
                }
                .padding(20)
            }
            .background(Theme.bg)
            .navigationTitle(L.t("Library"))
            .sheet(isPresented: $showPaywall) {
                PaywallView().environmentObject(store).dailyLightLocalized(store)
            }
        }
    }

    private func canAccess(free: Bool) -> Bool { free || store.isPro }

    private var plansSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(text: L.t("Reading plans"))
            ForEach(Plans.all) { plan in
                if canAccess(free: plan.free) {
                    NavigationLink {
                        PlanDetailView(plan: plan).environmentObject(store)
                    } label: { planCard(plan) }
                    .buttonStyle(.plain)
                } else {
                    Button { showPaywall = true } label: { planCard(plan) }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func planCard(_ plan: ReadingPlan) -> some View {
        let done = store.planProgress[plan.id]?.count ?? 0
        return Card {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(plan.title).font(.display(20)).foregroundStyle(Theme.ink)
                    Spacer()
                    ProBadge(isFree: canAccess(free: plan.free))
                }
                Text(plan.description).font(.subheadline).foregroundStyle(Theme.muted)
                ProgressView(value: Double(done), total: Double(max(plan.days.count, 1)))
                    .tint(Theme.gold)
                Text(L.f("%d of %d days", done, plan.days.count))
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
            }
        }
    }

    private var playlistsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(text: L.t("Worship music"))
            if let title = store.audio.nowPlayingTitle {
                Card {
                    HStack {
                        Image(systemName: "music.note")
                            .foregroundStyle(Theme.gold)
                        Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
                        Spacer()
                        Button {
                            store.audio.togglePlayPause()
                        } label: {
                            Image(systemName: store.audio.isPlaying ? "pause.circle" : "play.circle")
                                .font(.title2)
                                .foregroundStyle(Theme.gold)
                        }
                        Button { store.audio.stopMusic() } label: {
                            Image(systemName: "stop.circle")
                                .font(.title2)
                                .foregroundStyle(Theme.muted)
                        }
                    }
                }
            }
            ForEach(Content.playlists) { playlist in
                Card {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text(playlist.title).font(.display(20)).foregroundStyle(Theme.ink)
                            Spacer()
                            ProBadge(isFree: canAccess(free: playlist.free))
                        }
                        Text(playlist.description).font(.subheadline).foregroundStyle(Theme.muted)
                        ForEach(playlist.tracks) { track in
                            Button {
                                if canAccess(free: playlist.free) {
                                    store.audio.play(track: track)
                                    store.lastListened = playlist.id
                                } else {
                                    showPaywall = true
                                }
                            } label: {
                                HStack {
                                    Image(systemName: "play.circle")
                                    Text(track.title).font(.subheadline)
                                    Spacer()
                                    Text(L.f("%d min", track.minutes)).font(.footnote).foregroundStyle(Theme.muted)
                                }
                                .foregroundStyle(Theme.ink)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    private var coursesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(text: L.t("Short courses"))
            ForEach(Content.courses) { course in
                if canAccess(free: course.free) {
                    NavigationLink {
                        CourseDetailView(course: course).environmentObject(store)
                    } label: { courseCard(course) }
                    .buttonStyle(.plain)
                } else {
                    Button { showPaywall = true } label: { courseCard(course) }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func courseCard(_ course: Course) -> some View {
        let done = store.courseProgress[course.id]?.count ?? 0
        return Card {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(course.title).font(.display(20)).foregroundStyle(Theme.ink)
                    Spacer()
                    ProBadge(isFree: canAccess(free: course.free))
                }
                Text(course.description).font(.subheadline).foregroundStyle(Theme.muted)
                Text(L.f("%d lessons · %d done", course.lessons.count, done))
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
            }
        }
    }

    private var devotionalsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(text: L.t("Devotionals"))
            ForEach(Content.devotionals) { devotional in
                NavigationLink {
                    DevotionalDetailView(devotional: devotional).environmentObject(store)
                } label: {
                    Card {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(devotional.title).font(.headline).foregroundStyle(Theme.ink)
                                Text(L.t(devotional.theme)).font(.footnote).foregroundStyle(Theme.muted)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").foregroundStyle(Theme.muted)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }
}

struct PlanDetailView: View {
    @Environment(\.l10n) private var L
    @EnvironmentObject var store: LightStore
    let plan: ReadingPlan
    @State private var readerRef: VerseRef?

    var body: some View {
        List {
            Section {
                Button(store.activePlanId == plan.id ? L.t("Active plan") : L.t("Make this my active plan")) {
                    store.activePlanId = plan.id
                }
                .foregroundStyle(Theme.gold)
            }
            ForEach(plan.days) { day in
                Section(L.f("Day %d", day.day)) {
                    ForEach(day.readings, id: \.self) { reading in
                        Button {
                            readerRef = VerseRef(bookId: reading.bookId, chapter: reading.chapter, verse: 1)
                        } label: {
                            HStack {
                                Text("\(BibleData.shared.book(reading.bookId)?.name ?? reading.bookId) \(reading.chapter)")
                                    .foregroundStyle(Theme.ink)
                                Spacer()
                                Image(systemName: "chevron.right").foregroundStyle(Theme.muted)
                            }
                        }
                    }
                    Button {
                        store.togglePlanDay(planId: plan.id, day: day.day)
                    } label: {
                        Label(store.isPlanDayDone(planId: plan.id, day: day.day) ? L.t("Day complete") : L.t("Mark day complete"),
                              systemImage: store.isPlanDayDone(planId: plan.id, day: day.day) ? "checkmark.circle" : "circle")
                            .foregroundStyle(store.isPlanDayDone(planId: plan.id, day: day.day) ? Theme.success : Theme.gold)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Theme.bg)
        .navigationTitle(plan.title)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $readerRef) { ref in
            NavigationStack {
                ReaderView(initialRef: ref, showsCloseButton: true).environmentObject(store)
            }
        }
    }
}

struct CourseDetailView: View {
    @Environment(\.l10n) private var L
    @EnvironmentObject var store: LightStore
    let course: Course

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(course.description).foregroundStyle(Theme.muted)
                ForEach(Array(course.lessons.enumerated()), id: \.offset) { index, lesson in
                    Card {
                        VStack(alignment: .leading, spacing: 12) {
                            Text(L.f("Day %d", index + 1)).font(.caption.weight(.semibold)).foregroundStyle(Theme.muted)
                            Text(lesson.title).font(.display(20)).foregroundStyle(Theme.ink)
                            VerseTextView(ref: VerseRef.parse(lesson.ref), size: store.textSize)
                            Text(lesson.body).foregroundStyle(Theme.ink).lineSpacing(store.lineSpacing)
                            Text(L.f("Practice: %@", lesson.practice))
                                .font(.subheadline)
                                .foregroundStyle(Theme.muted)
                            Button {
                                store.toggleLesson(courseId: course.id, index: index)
                            } label: {
                                Label(store.isLessonDone(courseId: course.id, index: index) ? L.t("Lesson complete") : L.t("Mark lesson complete"),
                                      systemImage: store.isLessonDone(courseId: course.id, index: index) ? "checkmark.circle" : "circle")
                                    .font(.subheadline.weight(.semibold))
                            }
                            .foregroundStyle(store.isLessonDone(courseId: course.id, index: index) ? Theme.success : Theme.gold)
                        }
                    }
                }
            }
            .padding(20)
        }
        .background(Theme.bg)
        .navigationTitle(course.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct DevotionalDetailView: View {
    @Environment(\.l10n) private var L
    @EnvironmentObject var store: LightStore
    let devotional: Devotional

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                SectionTitle(text: L.t(devotional.theme))
                Text(devotional.title).font(.display(28)).foregroundStyle(Theme.ink)
                Card { VerseTextView(ref: VerseRef.parse(devotional.ref), size: store.textSize + 1) }
                Text(devotional.reflection)
                    .foregroundStyle(Theme.ink)
                    .lineSpacing(store.lineSpacing)
                Text(devotional.prayer)
                    .italic()
                    .foregroundStyle(Theme.muted)
                Button {
                    if store.audio.isSpeaking {
                        store.audio.stopSpeaking()
                    } else {
                        store.audio.speak("\(devotional.title). \(BibleData.shared.verseText(VerseRef.parse(devotional.ref))) \(devotional.reflection) \(devotional.prayer)")
                    }
                } label: {
                    Label(store.audio.isSpeaking ? L.t("Stop") : L.t("Listen"),
                          systemImage: store.audio.isSpeaking ? "stop.circle" : "play.circle")
                        .font(.headline)
                }
                .foregroundStyle(Theme.gold)
            }
            .padding(20)
        }
        .background(Theme.bg)
        .navigationTitle(devotional.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}
