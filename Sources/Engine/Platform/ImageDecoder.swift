import Foundation

// MARK: - ImageDecoder

protocol ImageDecoder: Sendable {
    func decode(_ data: Data) -> (any BrowserImage)?
}
