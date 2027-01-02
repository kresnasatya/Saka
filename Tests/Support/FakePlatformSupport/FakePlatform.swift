import Foundation

@testable import Engine

// MARK: - FakePlatform

struct FakePlatform: PlatformBackend {
    let fontProvider: any FontProvider = FakeFontProvider()

    var imageDecoder: any ImageDecoder { Self.refuse("images") }
    var httpTransport: any HTTPTransport { Self.refuse("the network") }
    var crypto: any CryptoProvider { Self.refuse("encryption") }

    func makeBitmapSurface(size: Size, target: RasterTarget) -> (any BitmapSurface)? {
        Self.refuse("a bitmap")
    }

    func makeImage(pixels: [UInt32], width: Int, height: Int) -> (any BrowserImage)? {
        return FakeImage(width: width, height: height)
    }

    func encode(_ image: any BrowserImage, as encoding: ImageEncoding) -> Data? {
        Self.refuse("images")
    }

    func makeScriptEngine(watching watch: GlobalWatch?) -> any ScriptEngine {
        Self.refuse("a script engine")
    }

    func makeScriptGroup() -> any ScriptGroup {
        return FakeScriptGroup()
    }

    func makePageEngine(in group: any ScriptGroup, watching watch: GlobalWatch?) -> any ScriptEngine {
        Self.refuse("a script engine")
    }

    func digest(_ data: Data, using algorithm: DigestAlgorithm) -> Data {
        Self.refuse("a digest")
    }

    func availableCacheSpace(at address: URL) -> Int? {
        return nil
    }

    @MainActor
    func makeSpeechSynthesizer() -> any SpeechSynthesizer {
        Self.refuse("speech")
    }

    private static func refuse(_ service: String) -> Never {
        fatalError("Tests on the fake platform cannot use \(service). Move the test to a target with RealPlatformSupport, or write it without.")
    }
}

// MARK: - FakeScriptGroup

private final class FakeScriptGroup: ScriptGroup {}
