// MARK: - DateScanner

// HTML §2.3.5: dates count in days, and times in milliseconds.
struct DateScanner {
    private var rest: Substring.UTF8View

    init(_ text: String) {
        self.rest = Substring(text).utf8
    }

    var isAtEnd: Bool { rest.isEmpty }

    // HTML §2.3.5.1
    mutating func month() -> (year: Int, month: Int)? {
        guard let year: Int = year(), skip("-"), let month: Int = twoDigits(1...12) else { return nil }
        return (year, month)
    }

    // HTML §2.3.5.2
    mutating func date() -> Int? {
        guard let (year, month): (Int, Int) = month(), skip("-"), let day: Int = twoDigits(1...Self.length(of: month, in: year)) else { return nil }
        return Self.days(before: year) + (1..<month).reduce(0, { $0 + Self.length(of: $1, in: year) }) + day - 1
    }

    // HTML §2.3.5.8: a week starts on Monday, and the first one of a year holds its first Thursday.
    mutating func week() -> Int? {
        guard let year: Int = year(), skip("-"), skip("W"), let week: Int = twoDigits(1...53) else { return nil }
        let start: Int = Self.firstMonday(of: year) + (week - 1) * 7
        return start < Self.firstMonday(of: year + 1) ? start : nil
    }

    // HTML §2.3.5.4
    mutating func time() -> Double? {
        guard let hour: Int = twoDigits(0...23), skip(":"), let minute: Int = twoDigits(0...59) else { return nil }
        let minutes: Double = Double((hour * 60 + minute) * 60_000)
        guard skip(":") else { return minutes }
        guard let second: Int = twoDigits(0...59) else { return nil }
        let seconds: Double = minutes + Double(second * 1000)
        guard skip(".") else { return seconds }
        let digits: [Int] = digits()
        guard (1...3).contains(digits.count) else { return nil }
        return seconds + Double(digits.reduce(0, { $0 * 10 + $1 })) * [100, 10, 1][digits.count - 1]
    }

    mutating func skip(_ character: Unicode.Scalar) -> Bool {
        guard rest.first == UInt8(ascii: character) else { return false }
        rest.removeFirst()
        return true
    }

    // MARK: - Digits

    private mutating func year() -> Int? {
        let digits: [Int] = digits()
        guard (4...6).contains(digits.count) else { return nil }
        let year: Int = digits.reduce(0, { $0 * 10 + $1 })
        return year > 0 && year <= 275_760 ? year : nil
    }

    private mutating func twoDigits(_ range: ClosedRange<Int>) -> Int? {
        let digits: [Int] = digits()
        guard digits.count == 2 else { return nil }
        let number: Int = digits[0] * 10 + digits[1]
        return range.contains(number) ? number : nil
    }

    private mutating func digits() -> [Int] {
        let digits: Substring.UTF8View = rest.prefix(while: { (UInt8(ascii: "0")...UInt8(ascii: "9")).contains($0) })
        rest = rest.dropFirst(digits.count)
        return digits.map({ Int($0 - UInt8(ascii: "0")) })
    }

    // MARK: - Calendar

    private static func length(of month: Int, in year: Int) -> Int {
        let isLeap: Bool = year % 4 == 0 && (year % 100 != 0 || year % 400 == 0)
        return month == 2 ? (isLeap ? 29 : 28) : [4, 6, 9, 11].contains(month) ? 30 : 31
    }

    private static func days(before year: Int) -> Int {
        let past: Int = year - 1
        return past * 365 + past / 4 - past / 100 + past / 400 - 719_162
    }

    private static func firstMonday(of year: Int) -> Int {
        let fourth: Int = days(before: year) + 3
        return fourth - (((fourth + 3) % 7) + 7) % 7
    }
}
