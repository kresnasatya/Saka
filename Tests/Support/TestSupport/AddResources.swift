@testable import Engine

// MARK: - addResources

func addResources(_ count: Int, to js: JSRuntime) throws {
    let record: ScriptValue = .object(["name": .string("x"), "initiatorType": .string("img"), "startTime": .number(0)])
    for _ in 0..<count { try js.engine.call("addResource", [record]) }
}
