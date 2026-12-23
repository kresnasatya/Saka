import Platform

// MARK: - Install platform

@_cdecl("saka_tests_install_platform")
public func installPlatformForTests() {
    NativePlatform.install()
}
