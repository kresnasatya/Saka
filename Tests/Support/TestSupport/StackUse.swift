import Foundation

// MARK: - Stack use

@MainActor
func withStackUsed(_ bytes: UInt, from start: UInt? = nil, _ body: () -> Void) {
    var marker: UInt8 = 0
    let here: UInt = withUnsafePointer(to: &marker, { UInt(bitPattern: $0) })
    let start: UInt = start ?? here
    guard start - here < bytes else { return body() }
    withStackUsed(bytes, from: start, body)
    marker = 1
}

let mostOfTheStack: UInt = 7 * 1024 * 1024
