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

// MARK: - Human-voice Audio Bible (Pro)
//
// World English Bible read by Winfred W. Henson, public domain, streamed
// per chapter from eBible.org ("You may download, copy, and listen to this
// recording of the Holy Bible freely"). File naming on the server is not
// uniform, so each book carries its verified folder, name, style, and
// starting sequence number (checked against the eBible.org directory
// listings, Dec 2026). Styles:
//   0 underscore: 01_01_Genesis_Chapter_One.mp3 (start = chapter offset)
//   1 space + 01: 01 0292 First Kings-Chapter One.mp3
//   2 space:      0368 Second Chronicles-Chapter One.mp3
//   3 Psalms:     0479 Psalms-One.mp3 (no "Chapter")
//   4 Proverbs:   0629 Proverbs-Chapter 001.mp3 (numeric chapter)
// Known server quirks handled below: Isaiah chapters 16 and 17 share
// sequence 0695 (so 17+ shift down one); Acts 13 has a trailing " 1";
// duplicate files for Psalm 71 / Luke 17 exist alongside the plain names
// used here. Any book missing from the table returns nil and the reader
// falls back to text-to-speech.
struct HumanAudioBook {
    let id: String
    let folder: String
    let name: String
    let style: Int
    let start: Int
}

extension BibleData {
    static let humanAudioBooks: [HumanAudioBook] = [
        HumanAudioBook(id: "GEN", folder: "01_Genesis", name: "Genesis", style: 0, start: 0),
        HumanAudioBook(id: "EXO", folder: "02_Exodus", name: "Exodus", style: 0, start: 0),
        HumanAudioBook(id: "LEV", folder: "03_Leviticus", name: "Leviticus", style: 0, start: 0),
        HumanAudioBook(id: "NUM", folder: "04_Numbers", name: "Numbers", style: 0, start: 0),
        HumanAudioBook(id: "DEU", folder: "05_Deuteronomy", name: "Deuteronomy", style: 0, start: 0),
        HumanAudioBook(id: "JOS", folder: "06_Joshua", name: "Joshua", style: 0, start: 0),
        HumanAudioBook(id: "JDG", folder: "07_Judges", name: "Judges", style: 0, start: 0),
        HumanAudioBook(id: "RUT", folder: "08_Ruth", name: "Ruth", style: 0, start: 0),
        HumanAudioBook(id: "1SA", folder: "09_First_Samuel", name: "First_Samuel", style: 0, start: 36),
        HumanAudioBook(id: "2SA", folder: "10_Second_Samuel", name: "Second Samuel", style: 1, start: 268),
        HumanAudioBook(id: "1KI", folder: "11_First_Kings", name: "First Kings", style: 1, start: 292),
        HumanAudioBook(id: "2KI", folder: "12_Second_Kings", name: "Second Kings", style: 1, start: 314),
        HumanAudioBook(id: "1CH", folder: "13_First_Chronicles", name: "First Chronicles", style: 1, start: 339),
        HumanAudioBook(id: "2CH", folder: "14_Second_Chronicles", name: "Second Chronicles", style: 2, start: 368),
        HumanAudioBook(id: "EZR", folder: "15_Ezra", name: "Ezra", style: 2, start: 404),
        HumanAudioBook(id: "NEH", folder: "16_Nehemiah", name: "Nehemiah", style: 1, start: 414),
        HumanAudioBook(id: "EST", folder: "17_Esther", name: "Esther", style: 1, start: 427),
        HumanAudioBook(id: "JOB", folder: "18_Job", name: "Job", style: 1, start: 437),
        HumanAudioBook(id: "PSA", folder: "19_Psalms", name: "Psalms", style: 3, start: 479),
        HumanAudioBook(id: "PRO", folder: "20_Proverbs", name: "Proverbs", style: 4, start: 629),
        HumanAudioBook(id: "ECC", folder: "21_Ecclesiastes", name: "Ecclesiastes", style: 2, start: 660),
        HumanAudioBook(id: "SNG", folder: "22_Song_of_Solomon", name: "Song of Solomon", style: 2, start: 672),
        HumanAudioBook(id: "ISA", folder: "23_Isaiah", name: "Isaiah", style: 1, start: 680),
        HumanAudioBook(id: "JER", folder: "24_Jeremiah", name: "Jeremiah", style: 1, start: 745),
        HumanAudioBook(id: "LAM", folder: "25_Lamentations", name: "Lamentations", style: 1, start: 797),
        HumanAudioBook(id: "EZK", folder: "26_Ezekiel", name: "Ezekiel", style: 1, start: 802),
        HumanAudioBook(id: "DAN", folder: "27_Daniel", name: "Daniel", style: 1, start: 850),
        HumanAudioBook(id: "HOS", folder: "28_Hosea", name: "Hosea", style: 1, start: 862),
        HumanAudioBook(id: "JOL", folder: "29_Joel", name: "Joel", style: 1, start: 876),
        HumanAudioBook(id: "AMO", folder: "30_Amos", name: "Amos", style: 1, start: 879),
        HumanAudioBook(id: "OBA", folder: "31_Obadiah", name: "Obadiah", style: 1, start: 888),
        HumanAudioBook(id: "JON", folder: "32_Jonah", name: "Jonah", style: 1, start: 889),
        HumanAudioBook(id: "MIC", folder: "33_Micah", name: "Micah", style: 1, start: 893),
        HumanAudioBook(id: "NAM", folder: "34_Nahum", name: "Nahum", style: 1, start: 900),
        HumanAudioBook(id: "HAB", folder: "35_Habakkuk", name: "Habakkuk", style: 1, start: 903),
        HumanAudioBook(id: "ZEP", folder: "36_Zephaniah", name: "Zephaniah", style: 1, start: 906),
        HumanAudioBook(id: "HAG", folder: "37_Haggai", name: "Haggai", style: 1, start: 909),
        HumanAudioBook(id: "ZEC", folder: "38_Zechariah", name: "Zechariah", style: 1, start: 911),
        HumanAudioBook(id: "MAL", folder: "39_Malachi", name: "Malachi", style: 1, start: 925),
        HumanAudioBook(id: "MAT", folder: "40_Matthew", name: "Matthew", style: 1, start: 929),
        HumanAudioBook(id: "MRK", folder: "41_Mark", name: "Mark", style: 2, start: 957),
        HumanAudioBook(id: "LUK", folder: "42_Luke", name: "Luke", style: 1, start: 973),
        HumanAudioBook(id: "JHN", folder: "43_John", name: "John", style: 2, start: 997),
        HumanAudioBook(id: "ACT", folder: "44_Acts", name: "Acts", style: 1, start: 1018),
        HumanAudioBook(id: "ROM", folder: "45_Romans", name: "Romans", style: 1, start: 1046),
        HumanAudioBook(id: "1CO", folder: "46_First_Corinthians", name: "First Corinthians", style: 1, start: 1062),
        HumanAudioBook(id: "2CO", folder: "47_Second_Corinthians", name: "Second Corinthians", style: 1, start: 1078),
        HumanAudioBook(id: "GAL", folder: "48_Galatians", name: "Galatians", style: 1, start: 1091),
        HumanAudioBook(id: "EPH", folder: "49_Ephesians", name: "Ephesians", style: 1, start: 1097),
        HumanAudioBook(id: "PHP", folder: "50_Philippians", name: "Philippians", style: 1, start: 1103),
        HumanAudioBook(id: "COL", folder: "51_Colossians", name: "Colossians", style: 1, start: 1107),
        HumanAudioBook(id: "1TH", folder: "52_First_Thessalonians", name: "First Thessalonians", style: 1, start: 1111),
        HumanAudioBook(id: "2TH", folder: "53_Second_Thessalonians", name: "Second Thessalonians", style: 1, start: 1116),
        HumanAudioBook(id: "1TI", folder: "54_First_Timothy", name: "First Timothy", style: 1, start: 1119),
        HumanAudioBook(id: "2TI", folder: "55_Second_Timothy", name: "Second Timothy", style: 1, start: 1125),
        HumanAudioBook(id: "TIT", folder: "56_Titus", name: "Titus", style: 1, start: 1129),
        HumanAudioBook(id: "PHM", folder: "57_Philemon", name: "Philemon", style: 1, start: 1132),
        HumanAudioBook(id: "HEB", folder: "58_Hebrews", name: "Hebrews", style: 1, start: 1133),
        HumanAudioBook(id: "JAS", folder: "59_James", name: "James", style: 1, start: 1146),
        HumanAudioBook(id: "1PE", folder: "60_First_Peter", name: "First Peter", style: 2, start: 1151),
        HumanAudioBook(id: "2PE", folder: "61_Second_Peter", name: "Second Peter", style: 1, start: 1156),
        HumanAudioBook(id: "1JN", folder: "62_First_John", name: "First John", style: 1, start: 1159),
        HumanAudioBook(id: "2JN", folder: "63_Second_John", name: "Second John", style: 1, start: 1164),
        HumanAudioBook(id: "3JN", folder: "64_Third_John", name: "Third John", style: 1, start: 1165),
        HumanAudioBook(id: "JUD", folder: "65_Jude", name: "Jude", style: 1, start: 1166),
        HumanAudioBook(id: "REV", folder: "66_Revelations", name: "Revelations", style: 1, start: 1167),
    ]

    func humanAudioURL(bookId: String, chapter: Int) -> URL? {
        guard chapter >= 1,
              let entry = Self.humanAudioBooks.first(where: { $0.id == bookId }),
              chapter <= chapterCount(bookId) else { return nil }
        let words = Self.numberWords(chapter)
        let file: String
        switch entry.style {
        case 0:
            let bookNumber = String(entry.folder.prefix(2))
            file = "\(bookNumber)_\(Self.padded(entry.start + chapter, 2))_\(entry.name)_Chapter_\(words.replacingOccurrences(of: " ", with: "_")).mp3"
        case 3:
            file = "\(Self.padded(entry.start + chapter - 1, 4)) \(entry.name)-\(words).mp3"
        case 4:
            file = "\(Self.padded(entry.start + chapter - 1, 4)) \(entry.name)-Chapter \(Self.padded(chapter, 3)).mp3"
        default:
            var sequence = entry.start + chapter - 1
            if bookId == "ISA", chapter >= 17 { sequence -= 1 }
            let suffix = (bookId == "ACT" && chapter == 13) ? " 1" : ""
            let prefix = entry.style == 1 ? "01 " : ""
            file = "\(prefix)\(Self.padded(sequence, 4)) \(entry.name)-Chapter \(words)\(suffix).mp3"
        }
        let path = "https://ebible.org/eng-web/audio/\(entry.folder)/\(file)"
        guard let encoded = path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) else {
            return nil
        }
        return URL(string: encoded)
    }

    private static func padded(_ value: Int, _ width: Int) -> String {
        let text = String(value)
        return text.count >= width ? text : String(repeating: "0", count: width - text.count) + text
    }

    /// English words for 1...150 as used in the server file names
    /// ("One", "Twenty One", "One Hundred Nineteen" — no "and").
    static func numberWords(_ value: Int) -> String {
        let ones = ["", "One", "Two", "Three", "Four", "Five", "Six", "Seven",
                    "Eight", "Nine", "Ten", "Eleven", "Twelve", "Thirteen",
                    "Fourteen", "Fifteen", "Sixteen", "Seventeen", "Eighteen",
                    "Nineteen"]
        let tens = ["", "", "Twenty", "Thirty", "Forty", "Fifty", "Sixty",
                    "Seventy", "Eighty", "Ninety"]
        if value >= 100 {
            let rest = value % 100
            return rest == 0 ? "\(ones[value / 100]) Hundred"
                             : "\(ones[value / 100]) Hundred \(numberWords(rest))"
        }
        if value >= 20 {
            let rest = value % 10
            return rest == 0 ? tens[value / 10] : "\(tens[value / 10]) \(ones[rest])"
        }
        return ones[value]
    }
}
