import Testing

@testable import Engine

@Suite struct ListMarkerTextTests {
    // CSS Counter Styles 3 §6.1 and §6.2
    @Test(arguments: [
        (ListStyle.Marker.decimal, 1, "1"), (.decimal, 0, "0"), (.decimal, -7, "-7"), (.decimalLeadingZero, 7, "07"), (.decimalLeadingZero, 12, "12"), (.decimalLeadingZero, -3, "-03"),
        (.lowerAlpha, 1, "a"), (.lowerAlpha, 26, "z"), (.lowerAlpha, 27, "aa"), (.upperAlpha, 52, "AZ"), (.lowerLatin, 703, "aaa"), (.upperLatin, 0, "0"), (.lowerAlpha, -1, "-1"),
        (.lowerRoman, 4, "iv"), (.upperRoman, 1994, "MCMXCIV"), (.upperRoman, 3999, "MMMCMXCIX"), (.upperRoman, 4000, "4000"), (.lowerRoman, 0, "0"),
    ] as [(ListStyle.Marker, Int, String)])
    func aNumberHasAText(marker: ListStyle.Marker, number: Int, expected: String) {
        #expect(marker.text(for: number) == expected)
    }

    @Test(arguments: [ListStyle.Marker.none, .disc, .circle, .square])
    func aShapeHasNone(marker: ListStyle.Marker) {
        #expect(marker.text(for: 3) == nil)
    }

    @Test func extremeNumbersAreSafe() {
        #expect(ListStyle.Marker.lowerAlpha.text(for: Int(Int32.max)) == "fxshrxw")
        #expect(ListStyle.Marker.decimalLeadingZero.text(for: Int(Int32.min)) == "-2147483648")
    }
}
