import Testing

@testable import Engine

@Suite struct SandboxFlagsTests {
    @Test(arguments: [
        (nil, []), ("", [.origin, .topNavigation, .navigation]), ("allow-scripts  unknown", [.origin, .topNavigation, .navigation]),
        ("Allow-Same-Origin", [.topNavigation, .navigation]), ("allow-top-navigation", [.origin, .navigation]),
        (" allow-same-origin\n\tallow-top-navigation ", [.navigation]), ("allow-same-originx", [.origin, .topNavigation, .navigation]),
    ] as [(String?, SandboxFlags)])
    func eachTokenLiftsItsOwnRestriction(attribute: String?, expected: SandboxFlags) {
        #expect(SandboxFlags(attribute: attribute) == expected)
    }
}
