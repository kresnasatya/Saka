// MARK: - CommittedGeometry

enum CommittedGeometry {
    @TaskLocal static var isReading: Bool = false

    static func read<Result>(_ body: () -> Result, when isNeeded: Bool = true) -> Result {
        return isNeeded ? $isReading.withValue(true, operation: body) : body()
    }
}
