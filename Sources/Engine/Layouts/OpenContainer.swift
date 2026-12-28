import Foundation

// MARK: - OpenContainer

enum OpenContainer {
    case grid(OpenGrid)
    case flex(OpenFlex)

    var id: LayoutID {
        switch self {
        case .grid(let grid): return grid.id
        case .flex(let flex): return flex.id
        }
    }
}
