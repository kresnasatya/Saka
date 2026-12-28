// MARK: - SelectBridge

struct SelectBridge {
    let frame: @MainActor () -> Frame?
    let nodeID: @MainActor (Int) -> NodeID?

    func register(on functions: any ScriptFunctions) {
        defineLookup("_selectOptions", on: functions, { dom, id in dom.options(of: id) })
        defineLookup("_selectedOptions", on: functions, { dom, id in dom.selectedOptions(of: id) })
        defineLookup("_selectOf", on: functions, { dom, id in dom.select(around: id).map({ [$0] }) ?? [] })

        functions.define("_optionText", {
            [frame, nodeID] (handle: Int) -> String in
            MainActor.assumeIsolated({
                guard let dom: DOMTree = frame()?.dom, let id: NodeID = nodeID(handle) else { return "" }
                return dom.optionText(of: id)
            })
        })
        defineChange("_setSelected", on: functions, { dom, id, isSelected in dom.setSelected(isSelected != 0, of: id) })
        defineChange("_setSelectedIndex", on: functions, { dom, id, index in dom.setSelectedIndex(index, of: id) })
    }

    private func defineLookup(_ name: String, on functions: any ScriptFunctions, _ find: @escaping @MainActor (DOMTree, NodeID) -> [NodeID]) {
        functions.define(name, {
            [frame, nodeID] (handle: Int) -> [Int] in
            MainActor.assumeIsolated({
                guard let dom: DOMTree = frame()?.dom, let id: NodeID = nodeID(handle) else { return [] }
                return find(dom, id).map({ Int($0.raw) })
            })
        })
    }

    private func defineChange(_ name: String, on functions: any ScriptFunctions, _ change: @escaping @MainActor (DOMTree, NodeID, Int) -> Void) {
        functions.define(name, {
            [frame, nodeID] (handle: Int, value: Int) -> Void in
            MainActor.assumeIsolated({
                guard let frame: Frame = frame(), let id: NodeID = nodeID(handle) else { return }
                change(frame.dom, id, value)
                frame.setNeedsStyleSubtree(frame.dom.ref(frame.dom.select(around: id) ?? id))
            })
        })
    }
}
