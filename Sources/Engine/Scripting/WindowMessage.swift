// MARK: - WindowMessage

struct WindowMessage {
    let data: String
    let origin: DocumentOrigin
    let source: Int
    let ports: [Int]

    // HTML §9.3.3 "window post message steps": "*" is anyone and "/" the origin of the sender.
    func isMeant(for receiver: DocumentOrigin, targetOrigin: String) -> Bool {
        switch targetOrigin {
        case "*": return true
        case "/": return receiver.isSameOrigin(as: origin)
        default: return receiver.isOrigin(of: WebURL(targetOrigin))
        }
    }

    var scriptValue: ScriptValue {
        return .object([
            "data": data.scriptValue, "origin": origin.serialized.scriptValue, "source": source.scriptValue, "ports": ports.scriptValue,
        ])
    }
}
