// MARK: - ContentAlignment

// CSS Box Alignment 3 §4.1 and §4.3
enum ContentAlignment: String {
    case normal
    case stretch
    case start
    case center
    case end
    case flexStart = "flex-start"
    case flexEnd = "flex-end"
    case left
    case right
    case spaceBetween = "space-between"
    case spaceAround = "space-around"
    case spaceEvenly = "space-evenly"

    var isHorizontal: Bool {
        return self == .left || self == .right
    }
}
