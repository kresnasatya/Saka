struct TabPresentation {
    var display: TabDisplayState = TabDisplayState()
    var scroll: ScrollState = ScrollState(scroll: 0, interestTop: 0, interestBottom: 0, maxScroll: 0)
    var render: TabRenderState = TabRenderState()
    var look: TabLook = TabLook()

    static let empty: TabPresentation = TabPresentation()
}
