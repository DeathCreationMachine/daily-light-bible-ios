import Foundation

struct VerseRef: Codable, Hashable {
    var bookId: String
    var chapter: Int
    var verse: Int
    var key: String { "\(bookId).\(chapter).\(verse)" }
    static func parse(_ s: String) -> VerseRef {
        let parts = s.split(separator: ".").map(String.init)
        guard parts.count == 3, let c = Int(parts[1]), let v = Int(parts[2]) else {
            return VerseRef(bookId: "GEN", chapter: 1, verse: 1)
        }
        return VerseRef(bookId: parts[0], chapter: c, verse: v)
    }
}

struct VerseNote: Codable, Identifiable {
    var id: String = UUID().uuidString
    var ref: VerseRef
    var text: String
    var createdAt: Date = Date()
}

struct JournalEntry: Codable, Identifiable {
    var id: String = UUID().uuidString
    var title: String
    var body: String
    var category: String
    var answered: Bool = false
    var createdAt: Date = Date()
}

struct SyncOp: Codable, Identifiable {
    var id: String = UUID().uuidString
    var kind: String
    var payload: String
    var createdAt: Date = Date()
}

enum AppearanceSetting: String, Codable, CaseIterable {
    case light, dark, system
    var label: String { rawValue.capitalized }
}

let freeLimit = 50
let journalCategories = ["Gratitude", "Family", "Health", "Work", "Guidance", "Others", "Personal"]
let goalOptions = ["Grow closer to God", "Find peace in anxiety", "Read the Bible daily",
                   "Pray more consistently", "Sleep better", "Heal and forgive", "Build a morning habit"]

extension VerseRef: Identifiable {
    var id: String { key }
}
