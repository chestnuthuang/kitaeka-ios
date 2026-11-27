import Foundation

/// A calendar date with no time or zone, stored as "YYYY-MM-DD" (SPEC §6). Days already planned keep their local
/// date when the user travels to another time zone.
struct LocalDate: Hashable, Comparable, Codable, Sendable, CustomStringConvertible {
    let year: Int
    let month: Int
    let day: Int

    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    init?(year: Int, month: Int, day: Int) {
        guard (1...12).contains(month), (1...LocalDate.daysInMonth(year: year, month: month)).contains(day) else { return nil }
        self.year = year
        self.month = month
        self.day = day
    }

    init?(_ string: String) {
        let parts = string.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]) else { return nil }
        self.init(year: year, month: month, day: day)
    }

    /// The date the given instant falls on in `timeZone`.
    init(_ date: Date, in timeZone: TimeZone) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        year = parts.year!
        month = parts.month!
        day = parts.day!
    }

    var string: String {
        String(format: "%04d-%02d-%02d", year, month, day)
    }

    var description: String { string }

    /// "YYYY-MM"
    var monthKey: String {
        String(format: "%04d-%02d", year, month)
    }

    /// ISO weekday: 1 = Monday … 7 = Sunday.
    var isoWeekday: ISOWeekday {
        let sundayFirst = Self.calendar.component(.weekday, from: noonUTC)
        return (sundayFirst + 5) % 7 + 1
    }

    func adding(days: Int) -> LocalDate {
        let date = Self.calendar.date(byAdding: .day, value: days, to: noonUTC)!
        return LocalDate(date, in: Self.calendar.timeZone)
    }

    /// Whole days from `self` to `other`; negative when `other` is earlier.
    func days(to other: LocalDate) -> Int {
        Self.calendar.dateComponents([.day], from: noonUTC, to: other.noonUTC).day!
    }

    var firstOfMonth: LocalDate {
        LocalDate(year: year, month: month, day: 1)!
    }

    var lastOfMonth: LocalDate {
        LocalDate(year: year, month: month, day: Self.daysInMonth(year: year, month: month))!
    }

    /// Every date from `self` through `end`, inclusive.
    func through(_ end: LocalDate) -> [LocalDate] {
        guard self <= end else { return [] }
        return (0...days(to: end)).map { adding(days: $0) }
    }

    static func daysInMonth(year: Int, month: Int) -> Int {
        switch month {
        case 2: isLeapYear(year) ? 29 : 28
        case 4, 6, 9, 11: 30
        default: 31
        }
    }

    static func isLeapYear(_ year: Int) -> Bool {
        (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
    }

    static func < (lhs: LocalDate, rhs: LocalDate) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }

    private var noonUTC: Date {
        Self.calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    init(from decoder: Decoder) throws {
        let string = try decoder.singleValueContainer().decode(String.self)
        guard let date = LocalDate(string) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Invalid local date \(string)"))
        }
        self = date
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(string)
    }
}
