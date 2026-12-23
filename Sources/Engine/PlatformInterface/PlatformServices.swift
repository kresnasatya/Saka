// MARK: - PlatformServices

package enum PlatformServices {
    nonisolated(unsafe) private static var installed: (any PlatformBackend)?

    package static func install(_ backend: any PlatformBackend) {
        installed = backend
    }

    static var backend: any PlatformBackend {
        guard let installed: any PlatformBackend else {
            fatalError("no platform installed: call NativePlatform.install() before using the engine")
        }
        return installed
    }
}
