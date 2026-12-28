// MARK: - CacheBudget

struct CacheBudget {
    static let memory: CacheBudget = CacheBudget(maximum: 32 * 1024 * 1024)

    let maximum: Int
    var pressure: MemoryPressure = .normal

    var total: Int { pressure == .normal ? maximum : maximum / 2 }
    var afterEviction: Int { total / 4 * 3 }
    var largestAnswer: Int { maximum / 8 }
}
