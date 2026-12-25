import Foundation

// MARK: - MissingAPILog

final class MissingAPILog {
    static let isEnabled: Bool = ProcessInfo.processInfo.environment["SAKA_MISSING_API_LOG"] == "1"

    static let names: [String: String] = load()
    private static let globals: Set<String> = Set((names["window"] ?? "").split(separator: " ").map({ String($0) }))

    private let output: (String) -> Void
    private let calls: APICallLog?
    private var seen: Set<String> = []
    private var isWatching: Bool = false

    init(calls: APICallLog? = nil, output: @escaping (String) -> Void) {
        self.calls = calls
        self.output = output
    }

    static func ifEnabled(page: String) -> MissingAPILog? {
        guard isEnabled else { return nil }
        return MissingAPILog(output: { print("Missing web API on \(page): \($0)") })
    }

    func alsoWriting(to calls: APICallLog?) -> MissingAPILog {
        return MissingAPILog(calls: calls, output: output)
    }

    var globalWatch: GlobalWatch {
        return GlobalWatch(names: Self.globals, report: { [self] in note($0) })
    }

    func start() {
        isWatching = true
    }

    func note(_ name: String) {
        guard isWatching else { return }
        calls?.note("missing \(name)")
        if seen.insert(name).inserted { output(name) }
    }

    private static func load() -> [String: String] {
        guard let url: URL = EngineResources.bundle.url(forResource: "web-api-names", withExtension: "txt"),
            let text: String = try? String(contentsOf: url, encoding: .utf8)
        else {
            fatalError("web-api-names.txt missing from bundle")
        }
        var names: [String: String] = [:]
        for line: Substring in text.split(whereSeparator: \.isNewline) where !line.hasPrefix("#") {
            let fields: [Substring] = line.split(separator: " ", maxSplits: 1)
            names[String(fields[0])] = String(fields[1])
        }
        return names
    }
}
