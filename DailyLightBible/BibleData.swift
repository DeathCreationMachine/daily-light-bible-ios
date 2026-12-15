import Foundation

struct BibleBook: Codable, Identifiable {
    let id: String
    let name: String
    let testament: String
    let chapters: [[String]]
}

private struct BibleFile: Codable {
    let translation: String
    let abbreviation: String
    let source: String
    let books: [BibleBook]
}

struct SearchHit: Identifiable {
    var id: String { ref.key }
    let ref: VerseRef
    let text: String
}

/// Bundled public-domain World English Bible (66 books / 1,189 chapters /
/// 31,103 verses), decoded once and cached. Fully offline.
final class BibleData {
    static let shared = BibleData()
    let translation: String
    let books: [BibleBook]
    private let byId: [String: BibleBook]

    private init() {
        var decoded: BibleFile?
        if let url = Bundle.main.url(forResource: "bible", withExtension: "json"),
           let data = try? Data(contentsOf: url) {
            decoded = try? JSONDecoder().decode(BibleFile.self, from: data)
        }
        translation = decoded?.translation ?? "World English Bible"
        books = decoded?.books ?? []
        byId = Dictionary(uniqueKeysWithValues: books.map { ($0.id, $0) })
    }

    func book(_ id: String) -> BibleBook? { byId[id] }
    func chapterCount(_ id: String) -> Int { byId[id]?.chapters.count ?? 0 }

    func verseText(_ ref: VerseRef) -> String {
        guard let book = byId[ref.bookId],
              book.chapters.indices.contains(ref.chapter - 1),
              book.chapters[ref.chapter - 1].indices.contains(ref.verse - 1) else { return "" }
        let text = book.chapters[ref.chapter - 1][ref.verse - 1]
        return text.isEmpty ? "—" : text
    }

    func refLabel(_ ref: VerseRef) -> String {
        "\(byId[ref.bookId]?.name ?? ref.bookId) \(ref.chapter):\(ref.verse)"
    }

    func chapterVerses(bookId: String, chapter: Int) -> [String] {
        guard let book = byId[bookId], book.chapters.indices.contains(chapter - 1) else { return [] }
        return book.chapters[chapter - 1]
    }

    func search(_ query: String, limit: Int = 60) -> [SearchHit] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard q.count >= 3 else { return [] }
        var hits: [SearchHit] = []
        for book in books {
            for (c, verses) in book.chapters.enumerated() {
                for (v, text) in verses.enumerated() where text.lowercased().contains(q) {
                    hits.append(SearchHit(ref: VerseRef(bookId: book.id, chapter: c + 1, verse: v + 1), text: text))
                    if hits.count >= limit { return hits }
                }
            }
        }
        return hits
    }

    // Curated daily-verse rotation (references only; text from bundled WEB).
    static let dailyVerseRefs: [String] = [
        "PSA.118.24", "LAM.3.22", "PSA.19.14", "ISA.41.10", "PHP.4.13", "JOS.1.9", "PSA.46.1", "PRO.3.5",
        "JHN.1.5", "ROM.15.13", "PSA.23.1", "MAT.11.28", "HEB.11.1", "PSA.121.2", "JER.29.11", "GAL.5.22",
        "PSA.34.8", "ISA.40.31", "2TI.1.7", "PSA.27.1", "JHN.14.27", "ROM.8.28", "PSA.90.12", "MIC.6.8",
        "PSA.51.10", "EPH.2.8", "PSA.16.11", "DEU.31.8", "PSA.37.4", "MAT.6.33", "PSA.42.11", "JHN.15.5",
        "PSA.103.2", "COL.3.23", "PSA.62.1", "ISA.26.3", "PSA.145.9", "HEB.13.5", "PSA.84.11", "ROM.12.12",
        "PSA.9.10", "JAS.1.5", "PSA.119.105", "1CO.13.13", "PSA.73.26", "ZEP.3.17", "PSA.100.4", "PHP.4.6",
        "PSA.31.24", "MAT.5.16", "PSA.86.11", "JHN.8.12", "PSA.143.8", "ROM.5.5", "PSA.66.20", "ISA.43.2",
        "PSA.94.19", "HEB.12.2", "PSA.55.22", "GEN.1.27",
    ]

    static func dayOfYear(_ date: Date = Date()) -> Int {
        Calendar.current.ordinality(of: .day, in: .year, for: date) ?? 1
    }

    func dailyVerse(_ date: Date = Date()) -> VerseRef {
        VerseRef.parse(Self.dailyVerseRefs[Self.dayOfYear(date) % Self.dailyVerseRefs.count])
    }

    func devotionalForDay(_ date: Date = Date()) -> Devotional {
        Content.devotionals[Self.dayOfYear(date) % Content.devotionals.count]
    }
}

/// Free rotating selection: always-free sessions plus 2 locked sessions that
/// rotate weekly (ported from the RN version).
func isSessionFree(_ session: PrayerSession, date: Date = Date()) -> Bool {
    if session.free { return true }
    let week = Int(date.timeIntervalSince1970 / (7 * 86400))
    let locked = Content.sessions.filter { !$0.free }
    guard !locked.isEmpty else { return false }
    let rotating = [locked[week % locked.count], locked[(week + 3) % locked.count]]
    return rotating.contains { $0.id == session.id }
}
