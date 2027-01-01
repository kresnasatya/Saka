import Foundation

// MARK: - LaneWork

struct LaneWork {
    var needs: RasterNeeds = RasterNeeds()
    var tiles: TileProgress = TileProgress()
    var generation: UInt64 = 0
    var isInFlight: Bool = false
}

// MARK: - RasterNeeds

struct RasterNeeds {
    var composite: Bool = false
    var raster: Bool = false
    var draw: Bool = false

    static let all: RasterNeeds = RasterNeeds(composite: true, raster: true, draw: true)

    var isEmpty: Bool { !composite && !raster && !draw }
}

// MARK: - TileProgress

struct TileProgress {
    private static let longestContinuation: UInt = 8

    var lastScroll: CGFloat = .nan
    private(set) var goesOn: Bool = false
    private var passes: UInt = 0

    mutating func begin() {
        if !goesOn { passes = 0 }
        goesOn = false
    }

    mutating func continueIfAllowed() -> Bool {
        guard passes < Self.longestContinuation else { return false }
        passes += 1
        goesOn = true
        return true
    }
}
