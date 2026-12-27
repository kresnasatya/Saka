// MARK: - WideKeyword

// CSS Cascading 4 §7.3 "Explicit Defaulting"
enum WideKeyword {
    case inherit
    case initial
    // CSS Cascading 4 §7.3.4: Saka keeps no earlier origin, so revert erases the declaration like unset.
    case unset

    init?(_ value: String) {
        switch value.utf8.count {
        case 5, 6, 7, 12: break
        default: return nil
        }
        switch value.lowercased() {
        case "inherit": self = .inherit
        case "initial": self = .initial
        case "unset", "revert", "revert-layer": self = .unset
        default: return nil
        }
    }

    static func resolve(in declarations: inout [String: String], parent: ComputedStyle?) -> Bool {
        var takesFromParent: Bool = false
        for (name, value) in declarations {
            guard let keyword: WideKeyword = WideKeyword(value), StyleText.isComputed(name) else { continue }
            let isInherited: Bool = StyleProperty(cssName: name).map({ StyleProperty.inherited.contains($0) }) ?? false
            switch keyword {
            case .inherit where !isInherited:
                declarations[name] = parent.flatMap({ StyleText.value(name, in: $0) })
                takesFromParent = true
            case .initial where isInherited:
                declarations[name] = StyleText.value(name, in: .initial)
            case .inherit, .initial, .unset:
                declarations[name] = nil
            }
        }
        return takesFromParent
    }
}
