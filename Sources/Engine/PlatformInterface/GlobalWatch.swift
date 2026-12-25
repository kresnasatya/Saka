// MARK: - GlobalWatch

package struct GlobalWatch {
    package let names: Set<String>
    package let report: (String) -> Void

    package init(names: Set<String>, report: @escaping (String) -> Void) {
        self.names = names
        self.report = report
    }
}
