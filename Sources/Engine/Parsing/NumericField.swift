import Foundation

// MARK: - NumericField

// HTML §4.10.5.1.7 to §4.10.5.1.12: the types whose value stands for a number.
enum NumericField: String {
    case date
    case dateTime = "datetime-local"
    case month
    case number
    case time
    case week

    private static let day: Double = 86_400_000

    func holds(_ value: String) -> Bool {
        return self == .number ? HTMLNumber.isValidFloatingPoint(value) : number(from: value) != nil
    }

    // HTML §4.10.5.1.7 to §4.10.5.1.12 "convert a string to a number"
    func number(from text: String) -> Double? {
        var scanner: DateScanner = DateScanner(text)
        let number: Double?
        switch self {
        case .number: return HTMLNumber.floatingPoint(text)
        case .date: number = scanner.date().map({ Double($0) * Self.day })
        case .month: number = scanner.month().map({ Double(($0.year - 1970) * 12 + $0.month - 1) })
        case .week: number = scanner.week().map({ Double($0) * Self.day })
        case .time: number = scanner.time()
        case .dateTime:
            guard let date: Int = scanner.date(), scanner.skip("T") || scanner.skip(" "), let time: Double = scanner.time() else { return nil }
            number = Double(date) * Self.day + time
        }
        return scanner.isAtEnd ? number : nil
    }

    // MARK: - Steps

    // HTML §4.10.5.3.8 "allowed value step"
    func step(_ attribute: String?) -> Double? {
        if attribute?.lowercased() == "any" { return nil }
        let step: Double? = HTMLNumber.floatingPoint(attribute).flatMap({ $0 > 0 ? $0 : nil })
        return (step ?? usualStep) * scale
    }

    // HTML §4.10.5.1.9: weeks are counted from the Monday before the first day of 1970.
    var usualStepBase: Double {
        return self == .week ? -259_200_000 : 0
    }

    // HTML §4.10.5.1.10: the hours after midnight follow the hours before it.
    var isPeriodic: Bool {
        return self == .time
    }

    private var usualStep: Double {
        return self == .time || self == .dateTime ? 60 : 1
    }

    private var scale: Double {
        switch self {
        case .number, .month: return 1
        case .date: return Self.day
        case .week: return 7 * Self.day
        case .time, .dateTime: return 1000
        }
    }
}
