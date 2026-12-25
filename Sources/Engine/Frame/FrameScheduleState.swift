struct FrameScheduleState {
    var needsRender: Bool
    var pageLoad: Task<Void, Never>?

    #if DEBUG
    var debugDumpDependencies: Bool
    #endif

    init() {
        self.needsRender = false
        self.pageLoad = nil
        #if DEBUG
        self.debugDumpDependencies = false
        #endif
    }
}
