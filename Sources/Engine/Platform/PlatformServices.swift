import Foundation

// MARK: - PlatformServices

enum PlatformServices {
    static let imageDecoder: any ImageDecoder = ImageIODecoder()
    static let fontProvider: any FontProvider = CTFontProvider()

    static func makeBitmapSurface(size: CGSize, target: RasterTarget) -> (any BitmapSurface)? {
        return CGBitmapSurface(size: size, target: target)
    }

    static func makeScriptEngine() -> any ScriptEngine {
        return JSCScriptEngine()
    }

    @MainActor
    static func makeSpeechSynthesizer() -> any SpeechSynthesizer {
        return AVFoundationSpeechSynthesizer()
    }
}
