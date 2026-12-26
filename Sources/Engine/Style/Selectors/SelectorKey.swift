import Foundation

enum SelectorKey: Hashable {
    case tag(String)
    case className(String)
    case id(String)
    case universal
    case host

    var rank: Int {
        switch self {
            case .host: return 4
            case .id: return 3
            case .className: return 2
            case .tag: return 1
            case .universal: return 0
        }
    }
}
