import Testing

@testable import Engine

// CSS Color 4 §6.1
struct ColorNameTests {
    @Test(arguments: [
        ("navy", 0, 0, 128), ("Crimson", 220, 20, 60), ("rebeccapurple", 102, 51, 153), ("aqua", 0, 255, 255), ("cyan", 0, 255, 255), ("darkslategrey", 47, 79, 79), ("darkslategray", 47, 79, 79),
        ("aliceblue", 240, 248, 255), ("yellowgreen", 154, 205, 50), ("lime", 0, 255, 0), ("green", 0, 128, 0), ("silver", 192, 192, 192), ("maroon", 128, 0, 0),
    ])
    func aNameIsAColor(name: String, red: Int, green: Int, blue: Int) {
        #expect(BrowserColor.parse(name) == BrowserColor(red: Double(red) / 255, green: Double(green) / 255, blue: Double(blue) / 255))
    }

    @Test(arguments: ["", "navyy", "light blue", "nonsense", "#navy"])
    func anythingElseIsNot(name: String) {
        #expect(BrowserColor.parse(name) == nil)
    }

    @Test func everyNameIsThere() {
        #expect(ColorNames.values.count == 148)
    }
}
