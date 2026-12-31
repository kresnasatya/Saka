// MARK: - AnimationKey

enum AnimationKey: Hashable {
    case property(StyleProperty)
    case keyframes(String, StyleProperty)

    var property: StyleProperty {
        switch self {
        case .property(let property), .keyframes(_, let property): return property
        }
    }
}
