// MARK: - StorageChange

// HTML §12.2.4, the StorageEvent members. Clearing the whole area has no key and no values.
struct StorageChange {
    let key: String?
    let oldValue: String?
    let newValue: String?
    let url: String
}

extension StorageChange: ScriptResult {
    var scriptValue: ScriptValue {
        return .object([
            "key": key.scriptValue, "oldValue": oldValue.scriptValue, "newValue": newValue.scriptValue, "url": url.scriptValue,
        ])
    }
}
