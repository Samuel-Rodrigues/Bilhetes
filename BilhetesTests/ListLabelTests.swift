import Foundation
import Testing
@testable import Bilhetes

struct ListLabelTests {
    let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Sao_Paulo")!
        return calendar
    }()

    /// Tuesday, 8 Dec 2026, 18:00 in São Paulo.
    var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 8, hour: 18))!
    }

    func date(day: Int, month: Int = 12, year: Int = 2026, hour: Int = 8, minute: Int = 15) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    @Test func todayShowsTheTime() {
        #expect(NoteModel.listDateLabel(for: date(day: 8), now: now, calendar: calendar) == "08:15")
    }

    @Test func yesterdayIsOntem() {
        #expect(NoteModel.listDateLabel(for: date(day: 7, hour: 23), now: now, calendar: calendar) == "Ontem")
    }

    @Test func lastWeekShowsTheWeekday() {
        let label = NoteModel.listDateLabel(for: date(day: 3), now: now, calendar: calendar)
        #expect(label.lowercased().hasPrefix("qui"))
    }

    @Test func olderShowsTheDay() {
        let label = NoteModel.listDateLabel(for: date(day: 1), now: now, calendar: calendar)
        #expect(label.hasPrefix("1 de dez"))
        let lastYear = NoteModel.listDateLabel(for: date(day: 20, month: 11, year: 2025), now: now, calendar: calendar)
        #expect(lastYear.contains("2025"))
    }

    @Test func secondLineIsNeverEmpty() {
        #expect(NoteModel.listLine(date: "08:15", summary: "") == "08:15  Nenhum texto adicional")
        #expect(NoteModel.listLine(date: "Ontem", summary: "Pão e café") == "Ontem  Pão e café")
    }
}
