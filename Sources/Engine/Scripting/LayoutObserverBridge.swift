import Foundation

// MARK: - LayoutObserverBridge

final class LayoutObserverBridge {
    private let frame: @MainActor () -> Frame?
    private let node: @MainActor (Int) -> NodeID?

    init(frame: @escaping @MainActor () -> Frame?, node: @escaping @MainActor (Int) -> NodeID?) {
        self.frame = frame
        self.node = node
    }

    func register(on functions: any ScriptFunctions) {
        functions.define("_watchLayout", {
            [frame] () -> Void in
            MainActor.assumeIsolated({ frame()?.watchLayout() })
        })

        functions.define("_observedSizes", {
            [self] (handle: Int) -> [Double] in
            MainActor.assumeIsolated({
                guard let frame: Frame = frame(), let id: NodeID = node(handle) else { return Array(repeating: 0, count: 7) }
                return frame.observedSizes(of: id).map({ Double($0) })
            })
        })

        functions.define("_intersection", {
            [self] (handle: Int, root: Int, rootMargin: [Double], scrollMargin: [Double]) -> [Double] in
            MainActor.assumeIsolated({
                guard let frame: Frame = frame(), let id: NodeID = node(handle) else { return Array(repeating: 0, count: 14) }
                let place: Frame.IntersectionRoot = root == -1 ? .window : node(root).map({ .element($0) }) ?? .document
                let margins: IntersectionMargins = IntersectionMargins(root: ObserverMargin(rootMargin), scroll: ObserverMargin(scrollMargin))
                return frame.intersection(of: id, with: place, margins: margins).map({ Double($0) })
            })
        })
    }
}
