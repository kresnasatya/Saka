// MARK: - RenderInput

struct RenderInput {
    var style: StyleWork
    var layout: LayoutWork
    var facts: RenderFacts
}

// MARK: - PreparedRender

struct PreparedRender {
    private var input: RenderInput?
    let note: RenderNote

    init(input: RenderInput, note: RenderNote) {
        self.input = input
        self.note = note
    }

    mutating func takeInput() -> RenderInput {
        guard let taken: RenderInput = input else { preconditionFailure("the render input was already taken") }
        input = nil
        return taken
    }
}
