import Foundation

// MARK: - PlatformBackend

package protocol PlatformBackend: Sendable {
    var imageDecoder: any ImageDecoder { get }
    var fontProvider: any FontProvider { get }

    func makeBitmapSurface(size: CGSize, target: RasterTarget) -> (any BitmapSurface)?
    func makeScriptEngine() -> any ScriptEngine
    @MainActor func makeSpeechSynthesizer() -> any SpeechSynthesizer
}
