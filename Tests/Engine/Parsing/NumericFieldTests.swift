import Testing

@testable import Engine

// HTML §2.3.4.3 and §2.3.5
@Suite
struct NumericFieldTests {
    @Test(arguments: [
        ("date", "1970-01-01", 0), ("date", "1970-01-02", 86_400_000), ("date", "2000-03-01", 951_868_800_000), ("date", "1969-12-31", -86_400_000), ("date", "0001-01-01", -62_135_596_800_000), ("month", "1970-02", 1), ("month", "1969-12", -1),
        ("week", "1970-W01", -259_200_000), ("week", "2020-W53", 1_609_113_600_000), ("time", "00:01", 60_000), ("time", "23:59:59.5", 86_399_500), ("datetime-local", "1970-01-01T00:00", 0), ("datetime-local", "1970-01-02 00:00:01.25", 86_401_250),
        ("number", "1.5", 1.5), ("number", "-.5e2", -50), ("number", " 12abc", 12), ("number", "+3", 3), ("number", "1.", 1), ("number", "2e", 2),
    ] as [(String, String, Double)])
    func textBecomesANumber(type: String, text: String, number: Double) throws {
        #expect(try #require(NumericField(rawValue: type)).number(from: text) == number)
    }

    @Test(arguments: [
        ("date", "2023-02-29"), ("date", "2024-13-01"), ("date", "2024-1-01"), ("date", "24-01-01"), ("date", "0000-01-01"), ("date", "2024-01-01x"), ("date", ""), ("month", "2024-00"), ("week", "2021-W53"), ("week", "2021-W00"), ("week", "2021-01"),
        ("time", "24:00"), ("time", "12:60"), ("time", "1:00"), ("time", "12:00:60"), ("time", "12:00:00."), ("time", "12:00:00.1234"), ("datetime-local", "2024-01-01"), ("datetime-local", "2024-01-01T"), ("number", ""), ("number", "x"), ("number", "-"), ("number", "1e999"),
        ("date", "99999999999999999999999-01-01"),
    ])
    func otherTextIsNoNumber(type: String, text: String) throws {
        #expect(try #require(NumericField(rawValue: type)).number(from: text) == nil)
    }

    @Test(arguments: [("1", true), ("-1.5E-3", true), (".5", true), ("+1", false), ("1.", false), (" 1", false), ("1 ", false), ("1e", false), ("1e999", false), ("", false), ("٣", false)])
    func onlyPlainNumbersAreValues(text: String, isValid: Bool) {
        #expect(NumericField.number.holds(text) == isValid)
    }
}
