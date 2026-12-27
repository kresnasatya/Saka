import Foundation

// MARK: - GCMKey

package struct GCMKey: Sendable {
    package let key: Data
    package let iv: Data
    package let additionalData: Data
}
