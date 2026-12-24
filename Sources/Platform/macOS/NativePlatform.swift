import Engine
import Foundation

// MARK: - NativePlatform

public enum NativePlatform {
    public static func install() {
        PlatformServices.install(MacOSBackend())
    }
}

// MARK: - MacOSBackend

private struct MacOSBackend: PlatformBackend {
    let imageDecoder: any ImageDecoder = ImageIODecoder()
    let fontProvider: any FontProvider = CTFontProvider()
    let httpTransport: any HTTPTransport = URLSessionHTTPTransport()

    func makeBitmapSurface(size: CGSize, target: RasterTarget) -> (any BitmapSurface)? {
        return CGBitmapSurface(size: size, target: target)
    }

    func makeScriptEngine() -> any ScriptEngine {
        return JSCScriptEngine()
    }

    @MainActor
    func makeSpeechSynthesizer() -> any SpeechSynthesizer {
        return AVFoundationSpeechSynthesizer()
    }
}
