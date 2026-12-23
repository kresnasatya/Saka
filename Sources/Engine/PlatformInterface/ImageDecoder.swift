import Foundation

// MARK: - ImageDecoder

package protocol ImageDecoder: Sendable {
    func decode(_ data: Data) -> (any BrowserImage)?
}
