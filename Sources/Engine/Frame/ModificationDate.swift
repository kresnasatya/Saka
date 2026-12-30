import Foundation

// MARK: - ModificationDate

// HTML §3.1.4 "lastModified": in the time zone of the user.
enum ModificationDate {
    static func text(of date: Date) -> String {
        let parts: DateComponents = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        let numbers: [Int] = [parts.month, parts.day, parts.year, parts.hour, parts.minute, parts.second].map({ $0 ?? 0 })
        return String(format: "%02d/%02d/%04d %02d:%02d:%02d", arguments: numbers)
    }
}
