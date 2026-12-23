import Engine
import Platform
import Foundation

NativePlatform.install()

guard let options: HeadlessOptions = parseArguments() else { usage() }

MainActor.assumeIsolated {
    runScene(options)
}
