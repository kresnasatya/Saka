// swift-tools-version: 6.2
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

// A test target links one of these. FakePlatformSupport has a fixed-width font and no JavaScriptCore.
let realPlatform: [Target.Dependency] = ["Platform", "RealPlatformSupport"]
let fakePlatform: [Target.Dependency] = ["FakePlatformSupport"]
let testGroups: [(name: String, folders: [String], platform: [Target.Dependency])] = [
    (name: "CoreTests", folders: ["Animation", "Geometry", "Parsing", "Scheduling", "Text"], platform: fakePlatform),
    (name: "ScriptingTests", folders: ["Scripting"], platform: realPlatform),
    (name: "StyleTests", folders: ["Style"], platform: fakePlatform),
    (name: "LayoutTests", folders: ["Layouts"], platform: fakePlatform),
    (name: "PageTests", folders: ["Accessibility", "Browser", "Diagnostic", "Frame"], platform: realPlatform),
    (name: "LoadingTests", folders: ["Networking"], platform: realPlatform),
    (name: "RenderingTests", folders: ["Display", "Images", "Presentation", "Raster"], platform: realPlatform),
]
// Debug builds optimize Engine, because its tests take six times as long without. Its asserts stay on.
// SAKA_PLAIN_DEBUG=1 turns this off, to step through Engine in a debugger.
let engineFlags: [SwiftSetting] =
    Context.environment["SAKA_PLAIN_DEBUG"] == nil ? [.unsafeFlags(["-O", "-assert-config", "Debug"], .when(configuration: .debug))] : []
let groupedFolders: [String] = testGroups.flatMap({ $0.folders })
// Folders of Tests/Engine outside testGroups. SwiftPM warns about files a target neither builds nor excludes.
let ungroupedFolders: [String] = ["PlatformInterface", "Resources"]
let groupTargets: [Target] = testGroups.map({ (group: (name: String, folders: [String], platform: [Target.Dependency])) -> Target in
    let otherGroups: [String] = groupedFolders.filter({ !group.folders.contains($0) })
    return .testTarget(
        name: group.name,
        dependencies: ["Engine", "TestSupport"] + group.platform,
        path: "Tests/Engine",
        exclude: ungroupedFolders + otherGroups,
        sources: group.folders
    )
})

let package = Package(
    name: "Saka",
    platforms: [
        .macOS(.v13)
    ],
    targets: [
        // Targets are the basic building blocks of a package, defining a module or a test suite.
        // Targets can depend on other targets in this package and products from dependencies.
        .executableTarget(
            name: "Saka",
            dependencies: ["Engine", "Platform"],
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        ),
        .executableTarget(
            name: "SakaHeadless",
            dependencies: ["Engine", "Platform"],
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        ),
        .target(
            name: "Engine",
            resources: [
                .process("Resources/globals.js"),
                .process("Resources/proxies.js"),
                .process("Resources/native-source.js"),
                .process("Resources/error-stacks.js"),
                .process("Resources/dom-exception.js"),
                .process("Resources/events.js"),
                .process("Resources/console.js"),
                .process("Resources/base64.js"),
                .process("Resources/pair-iterator.js"),
                .process("Resources/url-search-params.js"),
                .process("Resources/url.js"),
                .process("Resources/crypto.js"),
                .process("Resources/secure-context.js"),
                .process("Resources/crypto-algorithms.js"),
                .process("Resources/crypto-keys.js"),
                .process("Resources/crypto-work.js"),
                .process("Resources/crypto-key-formats.js"),
                .process("Resources/subtle-crypto.js"),
                .process("Resources/performance.js"),
                .process("Resources/performance-entries.js"),
                .process("Resources/performance-observer.js"),
                .process("Resources/resource-timing.js"),
                .process("Resources/browser-facts.js"),
                .process("Resources/navigator.js"),
                .process("Resources/timers.js"),
                .process("Resources/string-compilation.js"),
                .process("Resources/trusted-types.js"),
                .process("Resources/requests.js"),
                .process("Resources/headers.js"),
                .process("Resources/body.js"),
                .process("Resources/request.js"),
                .process("Resources/response.js"),
                .process("Resources/fetch.js"),
                .process("Resources/page-events.js"),
                .process("Resources/nodes.js"),
                .process("Resources/node-interfaces.js"),
                .process("Resources/node-lists.js"),
                .process("Resources/runtime.js"),
                .process("Resources/history.js"),
                .process("Resources/dom-token-list.js"),
                .process("Resources/node-edits.js"),
                .process("Resources/adoption.js"),
                .process("Resources/mutations.js"),
                .process("Resources/mutation-observer.js"),
                .process("Resources/resize-observer.js"),
                .process("Resources/intersection-observer.js"),
                .process("Resources/shadow-root.js"),
                .process("Resources/geometry.js"),
                .process("Resources/matrix.js"),
                .process("Resources/image-data.js"),
                .process("Resources/canvas.js"),
                .process("Resources/image-element.js"),
                .process("Resources/video-element.js"),
                .process("Resources/page-geometry.js"),
                .process("Resources/media-queries.js"),
                .process("Resources/screen.js"),
                .process("Resources/screen-orientation.js"),
                .process("Resources/css-style.js"),
                .process("Resources/node-tree.js"),
                .process("Resources/character-data.js"),
                .process("Resources/documents.js"),
                .process("Resources/document-write.js"),
                .process("Resources/attributes.js"),
                .process("Resources/forms.js"),
                .process("Resources/text-area.js"),
                .process("Resources/field-properties.js"),
                .process("Resources/validation.js"),
                .process("Resources/select.js"),
                .process("Resources/traversal.js"),
                .process("Resources/ranges.js"),
                .process("Resources/range-contents.js"),
                .process("Resources/css-sheets.js"),
                .process("Resources/mouse-events.js"),
                .process("Resources/keyboard-events.js"),
                .process("Resources/create-event.js"),
                .process("Resources/inner-text.js"),
                .process("Resources/message-ports.js"),
                .process("Resources/structured-data.js"),
                .process("Resources/text-encoding.js"),
                .process("Resources/abort.js"),
                .process("Resources/streams.js"),
                .process("Resources/microtasks.js"),
                .process("Resources/writable-streams.js"),
                .process("Resources/stream-pipes.js"),
                .process("Resources/blob.js"),
                .process("Resources/file.js"),
                .process("Resources/form-data.js"),
                .process("Resources/multipart.js"),
                .process("Resources/windows.js"),
                .process("Resources/workers.js"),
                .process("Resources/worker-scope.js"),
                .process("Resources/worker-calls.js"),
                .process("Resources/page-scope.js"),
                .process("Resources/rejection-log.js"),
                .process("Resources/missing-api-log.js"),
                .process("Resources/api-call-log.js"),
                .process("Resources/api-call-log-start.js"),
                .process("Resources/web-api-names.txt"),
                .process("Resources/browser.css"),
                .process("Resources/Broken_Image.png"),
                .process("Resources/tlds-alpha-by-domain.txt"),
                .process("Resources/public_suffix_list.dat"),
                .process("Resources/html-entities.txt"),
            ],
            swiftSettings: [.swiftLanguageMode(.v5)] + engineFlags
        ),
        .target(
            name: "Platform",
            dependencies: ["Engine"],
            sources: ["macOS"],
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        ),
        .target(
            name: "PlatformBootstrap",
            path: "Tests/Support/PlatformBootstrap"
        ),
        .testTarget(
            name: "TestSupport",
            dependencies: ["Engine"],
            path: "Tests/Support/TestSupport"
        ),
        .testTarget(
            name: "RealPlatformSupport",
            dependencies: ["Engine", "Platform", "PlatformBootstrap"],
            path: "Tests/Support/RealPlatformSupport"
        ),
        .testTarget(
            name: "FakePlatformSupport",
            dependencies: ["Engine", "PlatformBootstrap"],
            path: "Tests/Support/FakePlatformSupport"
        ),
        // Runs every folder of Tests/Engine that testGroups does not list.
        .testTarget(
            name: "EngineTests",
            dependencies: ["Engine", "TestSupport"] + realPlatform,
            path: "Tests/Engine",
            exclude: groupedFolders
        ),
        .testTarget(
            name: "SlowTests",
            dependencies: ["Engine", "TestSupport"] + realPlatform,
            path: "Tests/Slow"
        ),
        .testTarget(
            name: "PlatformTests",
            dependencies: ["Engine", "TestSupport"] + realPlatform,
            path: "Tests/Platform"
        ),
        .testTarget(
            name: "SakaTests",
            dependencies: ["Engine", "TestSupport", "Saka"] + realPlatform,
            path: "Tests/Saka"
        ),
        .testTarget(
            name: "SakaHeadlessTests",
            dependencies: ["Engine", "TestSupport", "SakaHeadless"] + realPlatform,
            path: "Tests/SakaHeadless"
        ),
    ] + groupTargets
)
