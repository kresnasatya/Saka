// MARK: - PseudoclassSelector
struct PseudoclassSelector: CSSSelector {
    static let supported: Set<String> = ["active", "checked", "disabled", "enabled", "focus", "focus-visible", "hover", "invalid", "optional", "required", "root", "valid"]

    let pseudoclass: String
    let base: any CSSSelector
    // Selectors 4 §15: a pseudo-class counts like a class.
    var priority: Int { 10 + base.priority }
    var hasSelectors: [HasSelector] { base.hasSelectors }
    var key: SelectorKey { base.key }

    func matches(_ snapshot: StyleSnapshot, _ index: Int) -> Bool {
        guard base.matches(snapshot, index) else { return false }
        let state: InteractionFlags = snapshot.node(index).state.interaction
        switch pseudoclass {
        case "focus": return state.isFocused
        case "focus-visible": return state.isFocusVisible
        case "hover": return state.isHovered
        case "active": return state.isActive
        case "checked": return snapshot.isChecked(index)
        case "disabled": return snapshot.isDisabled(index)
        case "enabled": return snapshot.canBeDisabled(index) && !snapshot.isDisabled(index)
        case "valid": return snapshot.node(index).state.isValid == true
        case "invalid": return snapshot.node(index).state.isValid == false
        case "required": return snapshot.isRequired(index) == true
        case "optional": return snapshot.isRequired(index) == false
        // Selectors 4 §13.1: :root is the root element of the document.
        case "root": return snapshot.parent(of: index) == nil
        default: return false
        }
    }
}
