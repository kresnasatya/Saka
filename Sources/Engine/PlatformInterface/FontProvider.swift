// MARK: - FontProvider

package protocol FontProvider: Sendable {
    func face(for description: FontDescription) -> any FontFace
}
