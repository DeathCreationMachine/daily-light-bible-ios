import Combine
import Foundation

/// Cloud sync is real: when signed in, AuthManager syncs this state to
/// the Daily Light backend (PUT/GET /sync, last-write-wins). Guests keep
/// everything on device only.
struct PersistedState: Codable {
    var onboarded = false
    var goals: [String] = []
    var userName: String?
    var userEmail: String?
    var provider: String?
    var appearance: AppearanceSetting = .system
    var textSize: Double = 18
    var lineSpacing: Double = 6
    var morningEnabled = true
    var morningHour = 7
    var morningMinute = 0
    var eveningEnabled = true
    var eveningHour = 21
    var eveningMinute = 0
    var streakVisible = true
    var backgroundMusic = false
    var bookmarks: [String] = []
    var highlights: [String: String] = [:]
    var notes: [VerseNote] = []
    var journal: [JournalEntry] = []
    var activityDates: [String] = []
    var graceUsedDates: [String] = []
    var todayDone: [String: [String]] = [:]
    var planProgress: [String: [Int]] = [:]
    var activePlanId: String?
    var courseProgress: [String: [Int]] = [:]
    var favorites: [String] = []
    var lastRead: VerseRef?
    var lastListened: String?
    var devPro = false
    var syncQueue: [SyncOp] = []
}

@MainActor
final class LightStore: ObservableObject {
    let monetization = Monetization()
    let audio = AudioManager()
    let auth = AuthManager()
    /// Called after local data changes (cloud-sync push hook).
    var dataChanged: (() -> Void)?
    /// Set while applying a synced state or account fields so those
    /// writes don't count as new local changes.
    var suppressDataChanged = false
    private var cancellables: Set<AnyCancellable> = []

    @Published var onboarded = false { didSet { save() } }
    @Published var goals: [String] = [] { didSet { save() } }
    @Published var userName: String? { didSet { save() } }
    @Published var userEmail: String? { didSet { save() } }
    @Published var provider: String? { didSet { save() } }
    @Published var appearance: AppearanceSetting = .system { didSet { save() } }
    /// Interface language: follows the iPhone language by default, manual
    /// override in More. Device-local (UserDefaults), never synced.
    @Published var languagePref: LanguagePref = .system {
        didSet { UserDefaults.standard.set(languagePref.rawValue, forKey: "languagePref") }
    }
    var lang: AppLang { languagePref.resolved }
    var l10n: L10n { L10n(lang: lang) }
    @Published var textSize: Double = 18 { didSet { save() } }
    @Published var lineSpacing: Double = 6 { didSet { save() } }
    @Published var morningEnabled = true { didSet { save() } }
    @Published var morningHour = 7 { didSet { save() } }
    @Published var morningMinute = 0 { didSet { save() } }
    @Published var eveningEnabled = true { didSet { save() } }
    @Published var eveningHour = 21 { didSet { save() } }
    @Published var eveningMinute = 0 { didSet { save() } }
    @Published var streakVisible = true { didSet { save() } }
    @Published var backgroundMusic = false { didSet { save() } }
    @Published var bookmarks: Set<String> = [] { didSet { save() } }
    @Published var highlights: [String: String] = [:] { didSet { save() } }
    @Published var notes: [VerseNote] = [] { didSet { save() } }
    @Published var journal: [JournalEntry] = [] { didSet { save() } }
    @Published var activityDates: [String] = [] { didSet { save() } }
    @Published var graceUsedDates: [String] = [] { didSet { save() } }
    @Published var todayDone: [String: [String]] = [:] { didSet { save() } }
    @Published var planProgress: [String: [Int]] = [:] { didSet { save() } }
    @Published var activePlanId: String? { didSet { save() } }
    @Published var courseProgress: [String: [Int]] = [:] { didSet { save() } }
    @Published var favorites: [String] = [] { didSet { save() } }
    @Published var lastRead: VerseRef? { didSet { save() } }
    @Published var lastListened: String? { didSet { save() } }
    @Published var devPro = false { didSet { save() } }
    @Published var syncQueue: [SyncOp] = [] { didSet { save() } }

    private var isLoading = true

    var isPro: Bool {
        #if DEBUG
        return monetization.isPro || devPro
        #else
        return monetization.isPro
        #endif
    }

    init() {
        languagePref = LanguagePref.stored
        load()
        isLoading = false
        monetization.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
        audio.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
        auth.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
        auth.attach(store: self)
    }

    // MARK: Persistence (Codable JSON in Application Support)
    private var fileURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("daily-light-state.json")
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let s = try? JSONDecoder().decode(PersistedState.self, from: data) else { return }
        onboarded = s.onboarded; goals = s.goals; userName = s.userName
        userEmail = s.userEmail; provider = s.provider; appearance = s.appearance
        textSize = s.textSize; lineSpacing = s.lineSpacing
        morningEnabled = s.morningEnabled; morningHour = s.morningHour; morningMinute = s.morningMinute
        eveningEnabled = s.eveningEnabled; eveningHour = s.eveningHour; eveningMinute = s.eveningMinute
        streakVisible = s.streakVisible; backgroundMusic = s.backgroundMusic
        bookmarks = Set(s.bookmarks); highlights = s.highlights; notes = s.notes
        journal = s.journal; activityDates = s.activityDates; graceUsedDates = s.graceUsedDates
        todayDone = s.todayDone; planProgress = s.planProgress; activePlanId = s.activePlanId
        courseProgress = s.courseProgress; favorites = s.favorites; lastRead = s.lastRead
        lastListened = s.lastListened; devPro = s.devPro; syncQueue = s.syncQueue
    }

    /// Current state as the sync document (device-only fields cleared).
    func syncSnapshot() -> PersistedState {
        var s = snapshot()
        s.devPro = false
        s.syncQueue = []
        return s
    }

    /// Adopt a synced state from another device. Keeps this device's
    /// onboarding/account fields; does not trigger a push back.
    func applySyncedState(_ s: PersistedState) {
        suppressDataChanged = true
        defer { suppressDataChanged = false }
        goals = s.goals
        appearance = s.appearance
        textSize = s.textSize; lineSpacing = s.lineSpacing
        morningEnabled = s.morningEnabled; morningHour = s.morningHour; morningMinute = s.morningMinute
        eveningEnabled = s.eveningEnabled; eveningHour = s.eveningHour; eveningMinute = s.eveningMinute
        streakVisible = s.streakVisible; backgroundMusic = s.backgroundMusic
        bookmarks = Set(s.bookmarks); highlights = s.highlights; notes = s.notes
        journal = s.journal; activityDates = s.activityDates; graceUsedDates = s.graceUsedDates
        todayDone = s.todayDone; planProgress = s.planProgress; activePlanId = s.activePlanId
        courseProgress = s.courseProgress; favorites = s.favorites; lastRead = s.lastRead
        lastListened = s.lastListened
        if let name = s.userName, !name.isEmpty { userName = name }
    }

    private func snapshot() -> PersistedState {
        var s = PersistedState()
        s.onboarded = onboarded; s.goals = goals; s.userName = userName
        s.userEmail = userEmail; s.provider = provider; s.appearance = appearance
        s.textSize = textSize; s.lineSpacing = lineSpacing
        s.morningEnabled = morningEnabled; s.morningHour = morningHour; s.morningMinute = morningMinute
        s.eveningEnabled = eveningEnabled; s.eveningHour = eveningHour; s.eveningMinute = eveningMinute
        s.streakVisible = streakVisible; s.backgroundMusic = backgroundMusic
        s.bookmarks = Array(bookmarks); s.highlights = highlights; s.notes = notes
        s.journal = journal; s.activityDates = activityDates; s.graceUsedDates = graceUsedDates
        s.todayDone = todayDone; s.planProgress = planProgress; s.activePlanId = activePlanId
        s.courseProgress = courseProgress; s.favorites = favorites; s.lastRead = lastRead
        s.lastListened = lastListened; s.devPro = devPro; s.syncQueue = syncQueue
        return s
    }

    private func save() {
        guard !isLoading else { return }
        if let data = try? JSONEncoder().encode(snapshot()) {
            try? data.write(to: fileURL, options: .atomic)
        }
        if !suppressDataChanged { dataChanged?() }
    }

    func deleteAllData() {
        try? FileManager.default.removeItem(at: fileURL)
        isLoading = true
        onboarded = false; goals = []; userName = nil; userEmail = nil; provider = nil
        bookmarks = []; highlights = [:]; notes = []; journal = []
        activityDates = []; graceUsedDates = []; todayDone = [:]
        planProgress = [:]; activePlanId = nil; courseProgress = [:]
        favorites = []; lastRead = nil; lastListened = nil; syncQueue = []
        isLoading = false
        save()
    }

    private func enqueueSync(_ kind: String, _ payload: String) {
        syncQueue.append(SyncOp(kind: kind, payload: payload))
        if syncQueue.count > 500 { syncQueue.removeFirst(syncQueue.count - 500) }
    }

    // MARK: Dates & streak (forgiving, fully offline)
    static func dayKey(_ date: Date = Date()) -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.calendar = Calendar.current
        return f.string(from: date)
    }

    func recordActivity() {
        let today = Self.dayKey()
        if !activityDates.contains(today) {
            // Grace repair: one missed day is forgiven once a week.
            let cal = Calendar.current
            if let yesterday = cal.date(byAdding: .day, value: -1, to: Date()),
               let dayBefore = cal.date(byAdding: .day, value: -2, to: Date()) {
                let yKey = Self.dayKey(yesterday)
                let recentGrace = graceUsedDates.contains {
                    guard let d = Self.parseDayKey($0) else { return false }
                    return Date().timeIntervalSince(d) < 7 * 86400
                }
                if !activityDates.contains(yKey),
                   activityDates.contains(Self.dayKey(dayBefore)),
                   !recentGrace {
                    graceUsedDates.append(yKey)
                }
            }
            activityDates.append(today)
            enqueueSync("activity", today)
        }
    }

    static func parseDayKey(_ s: String) -> Date? {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f.date(from: s)
    }

    var streak: Int {
        let set = Set(activityDates).union(graceUsedDates)
        var count = 0
        var cursor = Date()
        if !set.contains(Self.dayKey(cursor)) {
            cursor = Calendar.current.date(byAdding: .day, value: -1, to: cursor) ?? cursor
        }
        while set.contains(Self.dayKey(cursor)) {
            count += 1
            guard let prev = Calendar.current.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = prev
        }
        return count
    }

    // MARK: Today flow
    func isTodayStepDone(_ step: String) -> Bool {
        todayDone[Self.dayKey()]?.contains(step) ?? false
    }

    func completeTodayStep(_ step: String) {
        var steps = todayDone[Self.dayKey()] ?? []
        if !steps.contains(step) {
            steps.append(step)
            todayDone[Self.dayKey()] = steps
        }
        recordActivity()
    }

    // MARK: Verse actions (free limits: 50 notes / 50 highlights)
    func toggleBookmark(_ ref: VerseRef) {
        if bookmarks.contains(ref.key) { bookmarks.remove(ref.key) } else { bookmarks.insert(ref.key) }
        enqueueSync("bookmark", ref.key)
    }

    /// Returns false when the free highlight limit is reached.
    @discardableResult
    func setHighlight(_ ref: VerseRef, colorId: String?) -> Bool {
        if let colorId {
            if highlights[ref.key] == nil && !isPro && highlights.count >= freeLimit { return false }
            highlights[ref.key] = colorId
        } else {
            highlights.removeValue(forKey: ref.key)
        }
        enqueueSync("highlight", ref.key)
        return true
    }

    /// Returns false when the free notes limit is reached.
    @discardableResult
    func addNote(ref: VerseRef, text: String) -> Bool {
        if !isPro && notes.count >= freeLimit { return false }
        notes.insert(VerseNote(ref: ref, text: text), at: 0)
        enqueueSync("note", ref.key)
        return true
    }

    func deleteNote(_ note: VerseNote) { notes.removeAll { $0.id == note.id } }

    // MARK: Journal
    func addJournal(title: String, body: String, category: String) {
        journal.insert(JournalEntry(title: title, body: body, category: category), at: 0)
        recordActivity()
        enqueueSync("journal", title)
    }

    func toggleAnswered(_ entry: JournalEntry) {
        if let i = journal.firstIndex(where: { $0.id == entry.id }) {
            journal[i].answered.toggle()
        }
    }

    func deleteJournal(_ entry: JournalEntry) { journal.removeAll { $0.id == entry.id } }

    // MARK: Plans & courses
    func isPlanDayDone(planId: String, day: Int) -> Bool {
        planProgress[planId]?.contains(day) ?? false
    }

    func togglePlanDay(planId: String, day: Int) {
        var days = planProgress[planId] ?? []
        if days.contains(day) { days.removeAll { $0 == day } } else { days.append(day); recordActivity() }
        planProgress[planId] = days
    }

    func isLessonDone(courseId: String, index: Int) -> Bool {
        courseProgress[courseId]?.contains(index) ?? false
    }

    func toggleLesson(courseId: String, index: Int) {
        var done = courseProgress[courseId] ?? []
        if done.contains(index) { done.removeAll { $0 == index } } else { done.append(index); recordActivity() }
        courseProgress[courseId] = done
    }

    func toggleFavorite(_ id: String) {
        if favorites.contains(id) { favorites.removeAll { $0 == id } } else { favorites.append(id) }
    }
}
