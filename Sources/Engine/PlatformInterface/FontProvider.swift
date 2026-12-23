// MARK: - FontProvider

protocol FontProvider: Sendable {
    func face(for description: FontDescription) -> any FontFace
}
