import CryptoKit
import Engine
import Foundation

// MARK: - NativePlatform

public enum NativePlatform {
    public static func install() {
        PlatformServices.install(MacOSBackend())
    }

    public static func removeSystemCache(in directory: URL) {
        SystemCache.remove(in: directory)
    }

    public static func watchMemory() {
        Task.detached(priority: .utility, operation: {
            for await pressure: MemoryPressure in MemoryPressureMonitor.changes() { await pressure.reachedEngine() }
        })
    }
}

// MARK: - MacOSBackend

private struct MacOSBackend: PlatformBackend {
    let imageDecoder: any ImageDecoder = ImageIODecoder()
    let fontProvider: any FontProvider = CTFontProvider()
    let httpTransport: any HTTPTransport = URLSessionHTTPTransport()
    let crypto: any CryptoProvider = CryptoKitProvider()

    func makeBitmapSurface(size: Size, target: RasterTarget) -> (any BitmapSurface)? {
        return CGBitmapSurface(size: size, target: target)
    }

    func makeImage(pixels: [UInt32], width: Int, height: Int) -> (any BrowserImage)? {
        return CGBrowserImage(pixels: pixels, width: width, height: height)
    }

    func encode(_ image: any BrowserImage, as encoding: ImageEncoding) -> Data? {
        return ImageIOEncoder.encode(image.cgImage, as: encoding)
    }

    func makeScriptEngine(watching watch: GlobalWatch?) -> any ScriptEngine {
        return JSCScriptEngine(watching: watch)
    }

    func makeScriptGroup() -> any ScriptGroup {
        return JSCScriptGroup()
    }

    func makePageEngine(in group: any ScriptGroup, watching watch: GlobalWatch?) -> any ScriptEngine {
        guard let group: JSCScriptGroup = group as? JSCScriptGroup else { preconditionFailure("a script group of another platform") }
        return JSCScriptEngine(in: group, watching: watch)
    }

    func digest(_ data: Data, using algorithm: DigestAlgorithm) -> Data {
        switch algorithm {
        case .sha256: return Data(SHA256.hash(data: data))
        case .sha384: return Data(SHA384.hash(data: data))
        case .sha512: return Data(SHA512.hash(data: data))
        }
    }

    func availableCacheSpace(at address: URL) -> Int? {
        return SystemCache.availableSpace(at: address)
    }

    @MainActor
    func makeSpeechSynthesizer() -> any SpeechSynthesizer {
        return AVFoundationSpeechSynthesizer()
    }
}
