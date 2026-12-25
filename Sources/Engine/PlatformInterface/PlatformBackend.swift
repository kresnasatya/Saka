import Foundation

// MARK: - PlatformBackend

package protocol PlatformBackend: Sendable {
    var imageDecoder: any ImageDecoder { get }
    var fontProvider: any FontProvider { get }
    var httpTransport: any HTTPTransport { get }

    func makeBitmapSurface(size: Size, target: RasterTarget) -> (any BitmapSurface)?
    func makeScriptEngine(watching: GlobalWatch?) -> any ScriptEngine
    func digest(_ data: Data, using algorithm: DigestAlgorithm) -> Data
    @MainActor func makeSpeechSynthesizer() -> any SpeechSynthesizer
}

extension PlatformBackend {
    func makeScriptEngine() -> any ScriptEngine {
        return makeScriptEngine(watching: nil)
    }
}
