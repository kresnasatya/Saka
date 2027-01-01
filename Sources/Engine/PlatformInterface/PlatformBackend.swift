import Foundation

// MARK: - PlatformBackend

package protocol PlatformBackend: Sendable {
    var imageDecoder: any ImageDecoder { get }
    var fontProvider: any FontProvider { get }
    var httpTransport: any HTTPTransport { get }
    var crypto: any CryptoProvider { get }

    func makeBitmapSurface(size: Size, target: RasterTarget) -> (any BitmapSurface)?
    func makeImage(pixels: [UInt32], width: Int, height: Int) -> (any BrowserImage)?
    func encode(_ image: any BrowserImage, as encoding: ImageEncoding) -> Data?
    func makeScriptEngine(watching: GlobalWatch?) -> any ScriptEngine
    func makeScriptGroup() -> any ScriptGroup
    func makePageEngine(in group: any ScriptGroup, watching: GlobalWatch?) -> any ScriptEngine
    func digest(_ data: Data, using algorithm: DigestAlgorithm) -> Data
    func availableCacheSpace(at address: URL) -> Int?
    @MainActor func makeSpeechSynthesizer() -> any SpeechSynthesizer
}

extension PlatformBackend {
    func makeScriptEngine() -> any ScriptEngine {
        return makeScriptEngine(watching: nil)
    }
}
