import Foundation

struct PlanReading: Hashable {
    let bookId: String
    let chapter: Int
}

struct PlanDay: Identifiable {
    var id: Int { day }
    let day: Int
    let readings: [PlanReading]
}

struct ReadingPlan: Identifiable {
    let id: String
    let title: String
    let description: String
    let free: Bool
    let days: [PlanDay]
}

enum Plans {
    private static func chaptersOf(_ bookIds: [String]) -> [PlanReading] {
        var out: [PlanReading] = []
        for id in bookIds {
            for c in 1...max(BibleData.shared.chapterCount(id), 1) {
                out.append(PlanReading(bookId: id, chapter: c))
            }
        }
        return out
    }

    private static func spread(_ bookIds: [String], totalDays: Int) -> [PlanDay] {
        let all = chaptersOf(bookIds)
        guard !all.isEmpty else { return [] }
        return (0..<totalDays).map { d in
            let start = d * all.count / totalDays
            let end = (d + 1) * all.count / totalDays
            let slice = Array(all[start..<max(end, start + 1)])
            return PlanDay(day: d + 1, readings: slice)
        }
    }

    static let all: [ReadingPlan] = {
        let books = BibleData.shared.books
        let allIds = books.map(\.id)
        let ntIds = books.filter { $0.testament == "NT" }.map(\.id)
        return [
            ReadingPlan(id: "bible-in-a-year", title: "Bible in a Year",
                        description: "The whole Bible in 365 days — about 3–4 chapters a day, in order.",
                        free: true, days: spread(allIds, totalDays: 365)),
            ReadingPlan(id: "new-testament-90", title: "New Testament in 90 Days",
                        description: "Matthew to Revelation in three months.",
                        free: false, days: spread(ntIds, totalDays: 90)),
            ReadingPlan(id: "psalms-30", title: "Psalms in 30 Days",
                        description: "Five psalms a day for a month of honest prayer.",
                        free: false, days: spread(["PSA"], totalDays: 30)),
            ReadingPlan(id: "gospels-30", title: "The Gospels in 30 Days",
                        description: "Walk with Jesus through Matthew, Mark, Luke, and John.",
                        free: false, days: spread(["MAT", "MRK", "LUK", "JHN"], totalDays: 30)),
            ReadingPlan(id: "proverbs-31", title: "Proverbs in 31 Days",
                        description: "A chapter of wisdom a day, for a month.",
                        free: false, days: spread(["PRO"], totalDays: 31)),
            ReadingPlan(id: "genesis-to-joshua", title: "Beginnings: Genesis to Joshua",
                        description: "Creation, covenant, exodus, and promise — in 60 days.",
                        free: false, days: spread(["GEN", "EXO", "LEV", "NUM", "DEU", "JOS"], totalDays: 60)),
        ]
    }()
}
