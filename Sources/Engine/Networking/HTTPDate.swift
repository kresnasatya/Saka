import Foundation

// MARK: - HTTPDate

// RFC 9110 §5.6.7
enum HTTPDate {
    static func parse(_ text: String) -> Date? {
        return formatter.date(from: text)
    }

    private static let formatter: DateFormatter = {
        let formatter: DateFormatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "GMT")
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss 'GMT'"
        return formatter
    }()
}
