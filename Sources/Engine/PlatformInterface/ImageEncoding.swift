// MARK: - ImageEncoding

public enum ImageEncoding: Equatable, Sendable {
    case png
    case jpeg(quality: Double)
}
