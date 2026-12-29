import Foundation

// MARK: - OpenContainer

enum OpenContainer {
    case grid(OpenGrid)
    case flex(OpenFlex)
    case table(OpenTable)

    var id: LayoutID {
        switch self {
        case .grid(let grid): return grid.id
        case .flex(let flex): return flex.id
        case .table(let table): return table.id
        }
    }
}
